#import "TsumugiClasses.h"

#define TSUMUGI_REALIZED (1u << 31)
#define TSUMUGI_INITIALIZED (1u << 29)
#define TSUMUGI_SUPERCLASS 0xB5AB

static CFMutableDictionaryRef TsumugiClassMap;
static NSString *TsumugiDirectory;
static NSArray<NSString *> *TsumugiPaired;
static void (^TsumugiUserFound)(void);
static CFMutableSetRef TsumugiSeenImages;

static const void *TsumugiMapped(void *pointer) {
	return pointer ? CFDictionaryGetValue(TsumugiClassMap, TsumugiStrip(pointer)) : NULL;
}

static void TsumugiSwitchReferences(const TsumugiHeader *header, const char *section) {
	unsigned long count;
	void **words = TsumugiSection(header, section, &count);

	for (unsigned long index = 0; index < count; index++) {
		const void *replacement = TsumugiMapped(words[index]);
		if (replacement && words[index] == TsumugiStrip(words[index])) TsumugiWrite(&words[index], (void *)replacement);
	}
}

static uint32_t TsumugiFlags(struct TsumugiClass *class) {
	return *(const uint32_t *)TsumugiStrip((void *)(class->bits & 0x00007FFFFFFFFFF8));
}

BOOL TsumugiIsRealized(struct TsumugiClass *class) {
	return TsumugiFlags(class) & TSUMUGI_REALIZED;
}

// The runtime keeps this on the metaclass.
BOOL TsumugiIsInitialized(Class class) {
	struct TsumugiClass *metaclass = (__bridge void *)object_getClass(class);
	return TsumugiIsRealized(metaclass) && TsumugiFlags(metaclass) & TSUMUGI_INITIALIZED;
}

void TsumugiSetSuperclass(struct TsumugiClass *class, void *superclass) {
	void *value = ptrauth_sign_unauthenticated(superclass, ptrauth_key_process_independent_data, ptrauth_blend_discriminator(&class->superclass, TSUMUGI_SUPERCLASS));
	TsumugiWrite(&class->superclass, value);
}

// The runtime has already gone through the old parents, so the new one still needs its +initialize.
void TsumugiMoveSubclass(Class class, Class superclass) {
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
	class_setSuperclass(class, superclass);
#pragma clang diagnostic pop
	class_getMethodImplementation(superclass, @selector(self));
}

// A class that isn't in use yet only needs its parent changed; the runtime lays it out on first use.
// One that was laid out on a stand-in from TsumugiFirstUse.m has room for ours, so it can still move.
static void TsumugiSwitchSubclasses(const TsumugiHeader *header) {
	unsigned long count;
	void **classes = TsumugiSection(header, "__objc_classlist", &count);

	for (unsigned long index = 0; index < count; index++) {
		struct TsumugiClass *class = TsumugiStrip(classes[index]);
		void *superclass = (void *)TsumugiMapped(class->superclass);
		if (!superclass) continue;

		if (!TsumugiIsRealized(class)) {
			struct TsumugiClass *metaclass = (__bridge void *)object_getClass((__bridge Class)(void *)class);
			TsumugiSetSuperclass(class, superclass);
			TsumugiSetSuperclass(metaclass, (void *)TsumugiMapped(metaclass->superclass));
		} else if (class_getInstanceSize((__bridge Class)TsumugiStrip(class->superclass)) >= class_getInstanceSize((__bridge Class)superclass)) {
			TsumugiMoveSubclass((__bridge Class)(void *)class, (__bridge Class)superclass);
		} else {
			TsumugiReport(@"%s is already in use, not switched", class_getName((__bridge Class)(void *)class));
			continue;
		}

		TsumugiReport(@"%s now extends ours", class_getName((__bridge Class)(void *)class));
	}
}

static BOOL TsumugiExtendsCurrent(struct TsumugiClass *class) {
	for (void *parent = TsumugiStrip(class->superclass); parent; parent = TsumugiStrip(((struct TsumugiClass *)parent)->superclass))
		if (CFDictionaryContainsValue(TsumugiClassMap, parent)) return YES;

	return NO;
}

// The shared cache comes with method caches for some classes, and those hold Apple's WebKit methods.
static void TsumugiClearPrebuiltCaches(const TsumugiHeader *header) {
	unsigned long count;
	void **classes = TsumugiSection(header, "__objc_classlist", &count);

	for (unsigned long index = 0; index < count; index++) {
		struct TsumugiClass *class = TsumugiStrip(classes[index]);
		struct TsumugiClass *metaclass = (__bridge void *)object_getClass((__bridge Class)(void *)class);
		if (TsumugiIsRealized(class) || (!class->prebuiltCache && !metaclass->prebuiltCache) || !TsumugiExtendsCurrent(class)) continue;

		TsumugiWrite(&class->prebuiltCache, NULL);
		TsumugiWrite(&metaclass->prebuiltCache, NULL);
		TsumugiReport(@"%s had a prebuilt cache", class_getName((__bridge Class)(void *)class));
	}
}

static void TsumugiCopyMethods(Class from, Class to) {
	class_respondsToSelector(from, @selector(self));

	Dl_info info;
	if (!dladdr((__bridge void *)from, &info)) return;

	const TsumugiHeader *framework = info.dli_fbase;

	unsigned int count = 0;
	Method *methods = class_copyMethodList(from, &count);

	for (unsigned int index = 0; index < count; index++) {
		IMP implementation = method_getImplementation(methods[index]);
		const void *code = ptrauth_strip((void *)implementation, ptrauth_key_function_pointer);
		if (TsumugiContains(framework, code) || TsumugiIsForwarder(code) || TsumugiIsReplaced(methods[index], framework) || method_getName(methods[index]) == @selector(initialize)) continue;

		BOOL added = class_addMethod(to, method_getName(methods[index]), implementation, method_getTypeEncoding(methods[index]));
		if (!added) TsumugiReport(@"%s %s kept ours", class_getName(from), sel_getName(method_getName(methods[index])));
	}

	free(methods);
}

// Categories attached to Apple's class are copied over. One that isn't attached yet is sent to ours.
static void TsumugiSwitchCategories(const TsumugiHeader *header, NSMutableSet<NSValue *> *extended) {
	for (NSString *section in @[@"__objc_catlist", @"__objc_catlist2"]) {
		unsigned long count;
		void **categories = TsumugiSection(header, section.UTF8String, &count);

		for (unsigned long index = 0; index < count; index++) {
			struct TsumugiCategory *category = TsumugiStrip(categories[index]);
			void *replacement = (void *)TsumugiMapped(category->target);
			if (!replacement) continue;

			[extended addObject:[NSValue valueWithPointer:category->target]];
			TsumugiWrite(&category->target, replacement);
		}
	}
}

static void TsumugiSwitchImage(const TsumugiHeader *header, NSMutableSet<NSValue *> *extended) {
	TsumugiSwitchReferences(header, "__objc_classrefs");
	TsumugiSwitchReferences(header, "__got");
	TsumugiSwitchSubclasses(header);
	TsumugiClearPrebuiltCaches(header);
	TsumugiSwitchCategories(header, extended);
}

// WebKit's own libraries only use each other: Apple's keep to Apple's and ours to ours.
static BOOL TsumugiIsSkipped(const char *path) {
	if (!path) return YES;

	NSString *image = @(path);
	if ([image.stringByDeletingLastPathComponent hasSuffix:TsumugiDirectory]) return YES;

	return [image hasPrefix:@"/System/Library/"] && [@[@"JavaScriptCore", @"WebCore", @"WebGPU", @"WebInspector", @"WebKit", @"WebKitLegacy"] containsObject:image.lastPathComponent];
}

static void TsumugiExtend(NSSet<NSValue *> *extended) {
	for (NSValue *value in extended) {
		Class from = (__bridge Class)value.pointerValue;
		Class to = TsumugiCurrentClass(from);
		TsumugiCopyMethods(from, to);
		TsumugiCopyMethods(object_getClass(from), object_getClass(to));
	}
}

static void TsumugiSwitchUser(const TsumugiHeader *header, const char *path, NSMutableSet<NSValue *> *extended) {
	if (!TsumugiIsLinked(header, TsumugiPaired) || TsumugiIsSkipped(path)) return;

	TsumugiReport(@"switching %s", path);
	if (TsumugiUserFound) {
		TsumugiUserFound();
		[TsumugiUserFound release];
		TsumugiUserFound = nil;
	}

	TsumugiSwitchImage(header, extended);
}

static void TsumugiImageAdded(const struct mach_header *header, intptr_t slide) {
	if (CFSetContainsValue(TsumugiSeenImages, header)) return;

	@autoreleasepool {
		Dl_info info;
		if (!TsumugiIsLinked((const TsumugiHeader *)header, TsumugiPaired) || !dladdr(header, &info)) return;

		NSMutableSet<NSValue *> *extended = [NSMutableSet set];
		TsumugiSwitchUser((const TsumugiHeader *)header, info.dli_fname, extended);
		TsumugiExtend(extended);
	}
}

Class TsumugiCurrentClass(Class class) {
	const void *replacement = TsumugiClassMap ? TsumugiMapped((__bridge void *)class) : NULL;
	return replacement ? (__bridge Class)replacement : class;
}

void TsumugiPairClass(Class class, Class replacement) {
	CFDictionarySetValue(TsumugiClassMap, (__bridge void *)class, (__bridge void *)replacement);
	CFDictionarySetValue(TsumugiClassMap, (__bridge void *)object_getClass(class), (__bridge void *)object_getClass(replacement));
}

// The runtime writes a line to standard error for every class that both frameworks have, and holds its lock while it does.
// An app that reads its own standard error through a pipe, as WhatsApp does for its log, needs that lock to read on: the pipe fills up and both wait forever.
// Sends those lines nowhere. Returns what TsumugiRestoreErrors needs, or -1 where nothing can fill up.
static int TsumugiMuteErrors(void) {
	struct stat info;
	if (fstat(STDERR_FILENO, &info) || (!S_ISFIFO(info.st_mode) && !S_ISSOCK(info.st_mode))) return -1;

	int errors = fcntl(STDERR_FILENO, F_DUPFD_CLOEXEC, STDERR_FILENO + 1);
	int nowhere = open("/dev/null", O_WRONLY | O_CLOEXEC);
	if (errors >= 0 && (nowhere < 0 || dup2(nowhere, STDERR_FILENO) < 0)) {
		close(errors);
		errors = -1;
	}
	if (nowhere >= 0) close(nowhere);

	return errors;
}

static void TsumugiRestoreErrors(int errors) {
	if (errors < 0) return;

	dup2(errors, STDERR_FILENO);
	close(errors);
}

static BOOL TsumugiPairClasses(const char *path, NSString *framework, CFMutableDictionaryRef pairs) {
	int errors = TsumugiMuteErrors();
	void *library = dlopen(framework.UTF8String, RTLD_NOW) ? dlopen(path, RTLD_NOW) : NULL;
	TsumugiRestoreErrors(errors);

	if (!library) {
		TsumugiReport(@"not loaded: %s", dlerror());
		return NO;
	}

	// dyld reports the resolved path of a library, which can differ from the one it was opened with.
	char resolved[PATH_MAX];
	const TsumugiHeader *system = TsumugiFindImage(framework.UTF8String);
	const TsumugiHeader *current = TsumugiFindImage(path) ?: (realpath(path, resolved) ? TsumugiFindImage(resolved) : NULL);
	if (!system || !current) {
		TsumugiReport(@"%@ not found among the loaded libraries", framework);
		return NO;
	}

	unsigned long count;
	void **classes = TsumugiSection(current, "__objc_classlist", &count);
	NSMutableDictionary<NSString *, NSValue *> *names = [NSMutableDictionary dictionaryWithCapacity:count];
	for (unsigned long index = 0; index < count; index++) names[@(class_getName((__bridge Class)classes[index]))] = [NSValue valueWithPointer:classes[index]];

	classes = TsumugiSection(system, "__objc_classlist", &count);
	for (unsigned long index = 0; index < count; index++) {
		void *replacement = names[@(class_getName((__bridge Class)classes[index]))].pointerValue;
		if (!replacement) {
			TsumugiReport(@"%s has no counterpart", class_getName((__bridge Class)classes[index]));
			continue;
		}

		// Looking a method up makes the runtime set the class up, without running its +initialize.
		// Adding methods to a class before that crashes.
		class_respondsToSelector((__bridge Class)replacement, @selector(self));
		CFDictionarySetValue(pairs, classes[index], replacement);
	}

	return YES;
}

static void TsumugiPairClassEntry(const void *class, const void *replacement, void *context) {
	TsumugiPairClass((__bridge Class) class, (__bridge Class)replacement);
}

BOOL TsumugiPrepareClasses(const char *directory, NSArray<NSString *> *frameworks) {
	CFMutableDictionaryRef pairs = CFDictionaryCreateMutable(NULL, 0, NULL, NULL);
	BOOL paired = YES;

	for (NSString *framework in frameworks) {
		NSString *path = [NSString stringWithFormat:@"%s/Tsumugi%@.dylib", directory, framework.lastPathComponent];
		paired = paired && TsumugiPairClasses(path.fileSystemRepresentation, framework, pairs);
	}

	if (paired) {
		TsumugiDirectory = [[@"/" stringByAppendingPathComponent:[@(directory).stringByDeletingLastPathComponent.lastPathComponent stringByAppendingPathComponent:@(directory).lastPathComponent]] copy];
		TsumugiPaired = [frameworks copy];
		TsumugiClassMap = CFDictionaryCreateMutable(NULL, 0, NULL, NULL);
		CFDictionaryApplyFunction(pairs, TsumugiPairClassEntry, NULL);
		TsumugiReport(@"%ld classes paired", CFDictionaryGetCount(pairs));
	}

	CFRelease(pairs);
	return paired;
}

static void TsumugiAddRealized(const void *class, const void *replacement, void *classes) {
	if (TsumugiIsRealized((struct TsumugiClass *)class)) CFDictionarySetValue(classes, class, replacement);
}

// Nothing can have changed a class that isn't laid out yet.
static void TsumugiMoveEarlierHooks(void) {
	CFMutableDictionaryRef classes = CFDictionaryCreateMutable(NULL, 0, NULL, NULL);
	CFDictionaryApplyFunction(TsumugiClassMap, TsumugiAddRealized, classes);

	for (NSString *framework in TsumugiPaired) TsumugiMoveHooks(classes, TsumugiFindImage(framework.UTF8String));
	CFRelease(classes);
}

// dyld also calls the function for every library already here. Those are done together first, so each extended class is only gone through once.
void TsumugiSwitchLoadedImages(void (^found)(void)) {
	TsumugiUserFound = [found copy];
	TsumugiSeenImages = CFSetCreateMutable(NULL, 0, NULL);

	NSMutableSet<NSValue *> *extended = [NSMutableSet set];
	uint32_t count = _dyld_image_count();
	for (uint32_t index = 0; index < count; index++) {
		const TsumugiHeader *header = (const TsumugiHeader *)_dyld_get_image_header(index);
		CFSetAddValue(TsumugiSeenImages, header);
		TsumugiSwitchUser(header, _dyld_get_image_name(index), extended);
	}

	TsumugiMoveEarlierHooks();
	TsumugiExtend(extended);
	_dyld_register_func_for_add_image(TsumugiImageAdded);
}
