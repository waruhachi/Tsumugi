#import "TsumugiFirstUse.h"

// The most any of the framework's classes grew is 816 bytes from iOS 16.3.1 to 17.7, which scripts/converter/growth.py checks, and 1144 bytes from iOS 14.8.
#define TSUMUGI_ROOM 2048

static NSString *TsumugiFramework;
static BOOL (^TsumugiLoad)(void);
static void (^TsumugiKept)(void);
static const TsumugiHeader *TsumugiSystem;
static CFMutableSetRef TsumugiSystemClasses;
static CFMutableDictionaryRef TsumugiWatched;
static os_unfair_lock TsumugiWatchedLock = OS_UNFAIR_LOCK_INIT;

// The second table holds the apps' classes that were given a stand-in, with the iOS class each of them extends.
// Never call the runtime or dyld with this lock: dyld runs TsumugiWatchAdded while it holds one of its own.
static CFMutableDictionaryRef TsumugiStandIns;
static CFMutableDictionaryRef TsumugiExtended;
static BOOL TsumugiExtendedClosed;
static os_unfair_lock TsumugiStandInsLock = OS_UNFAIR_LOCK_INIT;

static pthread_mutex_t TsumugiLoadLock = PTHREAD_MUTEX_INITIALIZER;
static _Thread_local BOOL TsumugiWorking;
static BOOL TsumugiStarting;
static _Atomic BOOL TsumugiFinished;
static BOOL TsumugiSwitched;

static BOOL TsumugiIsKindOfClass(id object, SEL selector, Class class) {
	Class current = TsumugiCurrentClass(class);
	for (Class parent = object_getClass(object); parent; parent = class_getSuperclass(parent))
		if (parent == class || parent == current) return YES;

	return NO;
}

static id TsumugiForwardingTarget(id class, SEL selector, SEL message) {
	return (id)TsumugiCurrentClass((Class) class);
}

// The message that counted as the first use is still on its way to iOS's class, and apps can hold on to that class. From here on it passes everything to ours.
static void TsumugiForward(Class class) {
	Class metaclass = object_getClass(class);
	class_replaceMethod(metaclass, @selector(forwardingTargetForSelector:), (IMP)TsumugiForwardingTarget, "@@::");

	// A +load here belongs to an app's category, and the runtime may still have to call it from there.
	unsigned int count = 0;
	Method *methods = class_copyMethodList(metaclass, &count);
	for (unsigned int index = 0; index < count; index++) {
		SEL selector = method_getName(methods[index]);
		if (selector == @selector(forwardingTargetForSelector:) || selector == @selector(initialize) || selector == @selector(load)) continue;

		method_setImplementation(methods[index], (IMP)_objc_msgForward);
	}
	free(methods);

	SEL inherited[] = {
		@selector(alloc),
		@selector(allocWithZone:),
		@selector(new),
		@selector(class),
		@selector(conformsToProtocol:),
		@selector(instanceMethodForSelector:),
		@selector(instanceMethodSignatureForSelector:),
		@selector(instancesRespondToSelector:),
		@selector(isSubclassOfClass:),
		@selector(methodForSelector:),
		@selector(respondsToSelector:),
	};
	for (NSUInteger index = 0; index < sizeof inherited / sizeof *inherited; index++) {
		Method method = class_getInstanceMethod(metaclass, inherited[index]);
		if (method) class_replaceMethod(metaclass, inherited[index], (IMP)_objc_msgForward, method_getTypeEncoding(method));
	}
}

static void TsumugiForwardWatched(const void *key, const void *original, void *context) {
	Class class = (Class)key;
	Class current = TsumugiCurrentClass(class);
	if (current == class) return;

	TsumugiForward(class);
	class_addMethod(current, @selector(isKindOfClass:), (IMP)TsumugiIsKindOfClass, "B@:#");
}

static void TsumugiPairStandIn(const void *class, const void *standIn, void *context) {
	TsumugiPairClass((Class)standIn, TsumugiCurrentClass((Class) class));
}

static void TsumugiMoveExtended(const void *key, const void *value, void *context) {
	Class class = (Class)key;
	Class superclass = (Class)value;
	Class current = TsumugiCurrentClass(superclass);
	if (current == superclass || class_getSuperclass(class) == current) return;

	class_respondsToSelector(class, @selector(self));
	TsumugiMoveSubclass(class, current);
}

// A library that another thread loads during the switch can get stand-ins that weren't paired. From here on TsumugiClasses.m sees every new library itself.
static void TsumugiMoveLeftBehind(void) {
	os_unfair_lock_lock(&TsumugiStandInsLock);
	TsumugiExtendedClosed = YES;
	CFDictionaryRef extended = CFDictionaryCreateCopy(NULL, TsumugiExtended);
	os_unfair_lock_unlock(&TsumugiStandInsLock);

	CFDictionaryApplyFunction(extended, TsumugiMoveExtended, NULL);
	CFRelease(extended);
}

static void TsumugiUse(Class class) {
	if (TsumugiFinished || TsumugiWorking) return;

	pthread_mutex_lock(&TsumugiLoadLock);
	if (!TsumugiFinished) {
		TsumugiWorking = YES;

		@autoreleasepool {
			TsumugiReport(@"%s used%@", class_getName(class), TsumugiReportCaller());
			TsumugiSwitched = TsumugiLoad();

			if (TsumugiSwitched) {
				os_unfair_lock_lock(&TsumugiStandInsLock);
				CFDictionaryRef standIns = CFDictionaryCreateCopy(NULL, TsumugiStandIns);
				os_unfair_lock_unlock(&TsumugiStandInsLock);
				CFDictionaryApplyFunction(standIns, TsumugiPairStandIn, NULL);
				CFRelease(standIns);

				TsumugiSwitchLoadedImages(nil);
				TsumugiMoveLeftBehind();

				os_unfair_lock_lock(&TsumugiWatchedLock);
				CFDictionaryRef watched = CFDictionaryCreateCopy(NULL, TsumugiWatched);
				os_unfair_lock_unlock(&TsumugiWatchedLock);
				CFDictionaryApplyFunction(watched, TsumugiForwardWatched, NULL);
				CFRelease(watched);
			} else {
				TsumugiKept();
			}

			TsumugiReport(@"%@", TsumugiSwitched ? @"done" : @"not switched");
		}

		TsumugiWorking = NO;
		TsumugiFinished = YES;
	}
	pthread_mutex_unlock(&TsumugiLoadLock);
}

static void *TsumugiWatchedOriginal(Class class) {
	os_unfair_lock_lock(&TsumugiWatchedLock);
	void *original = (void *)CFDictionaryGetValue(TsumugiWatched, class);
	os_unfair_lock_unlock(&TsumugiWatchedLock);

	return original;
}

// The runtime sends +initialize before the first message, and looks the method up afterwards.
static void TsumugiInitialize(Class used, SEL selector) {
	TsumugiUse(used);
	if (TsumugiSwitched) return;

	void *original = NULL;
	for (Class class = used; class && !original; class = class_getSuperclass(class)) original = TsumugiWatchedOriginal(class);
	if (original) ((void (*)(Class, SEL))original)(used, selector);
}

static void TsumugiWatch(Class class) {
	if (TsumugiWatchedOriginal(class)) return;

	class_respondsToSelector(class, @selector(self));
	Class metaclass = object_getClass(class);
	IMP original = method_getImplementation(class_getInstanceMethod(metaclass, @selector(initialize)));
	if (original == (IMP)TsumugiInitialize) original = method_getImplementation(class_getClassMethod(NSObject.class, @selector(initialize)));

	// If another thread was faster, "original" may already be the replacement, so the first one stays.
	os_unfair_lock_lock(&TsumugiWatchedLock);
	CFDictionaryAddValue(TsumugiWatched, class, (void *)original);
	os_unfair_lock_unlock(&TsumugiWatchedLock);

	class_replaceMethod(metaclass, @selector(initialize), (IMP)TsumugiInitialize, "v@:");
}

// Extends iOS's class with enough room for ours, because a class can't be laid out again once it's in use.
static Class TsumugiStandIn(Class class) {
	os_unfair_lock_lock(&TsumugiStandInsLock);
	Class standIn = (Class)CFDictionaryGetValue(TsumugiStandIns, class);
	os_unfair_lock_unlock(&TsumugiStandInsLock);
	if (standIn) return standIn;

	TsumugiWatch(class);
	const char *name = [@"Tsumugi_" stringByAppendingString:@(class_getName(class))].UTF8String;
	standIn = objc_allocateClassPair(class, name, 0);
	if (standIn) {
		class_addIvar(standIn, "_room", TSUMUGI_ROOM, 3, @encode(char[TSUMUGI_ROOM]));
		objc_registerClassPair(standIn);
	} else {
		standIn = objc_lookUpClass(name);
		if (!standIn) return Nil;
	}

	// Two threads can make one for the same class. Both use the first.
	os_unfair_lock_lock(&TsumugiStandInsLock);
	CFDictionaryAddValue(TsumugiStandIns, class, standIn);
	standIn = (Class)CFDictionaryGetValue(TsumugiStandIns, class);
	os_unfair_lock_unlock(&TsumugiStandInsLock);

	return standIn;
}

static void TsumugiExtendStandIn(struct TsumugiClass *class, Class superclass, Class standIn) {
	struct TsumugiClass *metaclass = (void *)object_getClass((Class)(void *)class);
	Class standInMetaclass = object_getClass(standIn);

	os_unfair_lock_lock(&TsumugiStandInsLock);
	if (!TsumugiExtendedClosed) {
		CFDictionarySetValue(TsumugiExtended, class, superclass);
		TsumugiSetSuperclass(class, standIn);
		TsumugiSetSuperclass(metaclass, standInMetaclass);
	}
	os_unfair_lock_unlock(&TsumugiStandInsLock);
}

static BOOL TsumugiExtendsSystem(struct TsumugiClass *class) {
	for (void *parent = TsumugiStrip(class->superclass); parent; parent = TsumugiStrip(((struct TsumugiClass *)parent)->superclass))
		if (CFSetContainsValue(TsumugiSystemClasses, parent)) return YES;

	return NO;
}

static void TsumugiWatchSubclasses(const TsumugiHeader *header) {
	unsigned long count;
	void **classes = TsumugiSection(header, "__objc_classlist", &count);

	for (unsigned long index = 0; index < count; index++) {
		struct TsumugiClass *class = TsumugiStrip(classes[index]);
		if (TsumugiIsRealized(class) || !TsumugiExtendsSystem(class)) continue;

		struct TsumugiClass *metaclass = (void *)object_getClass((Class)(void *)class);
		if (class->prebuiltCache) TsumugiWrite(&class->prebuiltCache, NULL);
		if (metaclass->prebuiltCache) TsumugiWrite(&metaclass->prebuiltCache, NULL);

		Class superclass = (Class)TsumugiStrip(class->superclass);
		Class standIn = CFSetContainsValue(TsumugiSystemClasses, superclass) ? TsumugiStandIn(superclass) : Nil;
		if (standIn) TsumugiExtendStandIn(class, superclass, standIn);
	}
}

static void TsumugiWatchReferences(const TsumugiHeader *header, const char *section) {
	unsigned long count;
	void **words = TsumugiSection(header, section, &count);

	for (unsigned long index = 0; index < count; index++) {
		Class class = (Class)words[index];
		if (CFSetContainsValue(TsumugiSystemClasses, class) && !class_isMetaClass(class)) TsumugiWatch(class);
	}
}

static void TsumugiWatchImage(const TsumugiHeader *header) {
	if (header == TsumugiSystem || !TsumugiIsLinked(header, @[TsumugiFramework])) return;

	TsumugiWatchReferences(header, "__objc_classrefs");
	TsumugiWatchReferences(header, "__got");
	TsumugiWatchSubclasses(header);
}

static void TsumugiWatchLoadedImages(void) {
	unsigned long count;
	void **classes = TsumugiSection(TsumugiSystem, "__objc_classlist", &count);
	CFMutableSetRef known = CFSetCreateMutable(NULL, 0, NULL);
	for (unsigned long index = 0; index < count; index++) {
		CFSetAddValue(known, classes[index]);
		CFSetAddValue(known, object_getClass((Class)classes[index]));
	}

	TsumugiWorking = YES;
	TsumugiSystemClasses = known;
	uint32_t images = _dyld_image_count();
	for (uint32_t index = 0; index < images; index++) TsumugiWatchImage((const TsumugiHeader *)_dyld_get_image_header(index));
	TsumugiWorking = NO;
}

static void TsumugiCheckInitialized(const void *class, const void *original, void *context) {
	if (TsumugiIsInitialized((Class) class)) *(Class *)context = (Class) class;
}

static Class TsumugiInitializedClass(void) {
	Class class = Nil;
	os_unfair_lock_lock(&TsumugiWatchedLock);
	CFDictionaryApplyFunction(TsumugiWatched, TsumugiCheckInitialized, &class);
	os_unfair_lock_unlock(&TsumugiWatchedLock);

	return class;
}

// The runtime doesn't know the new classes until dyld is done here. If something uses them before the main thread gets to this, the process stays on iOS's framework.
static void TsumugiWatchLater(void) {
	dispatch_async(dispatch_get_main_queue(), ^{
		if (TsumugiSystemClasses) return;

		TsumugiWatchLoadedImages();
		Class class = TsumugiInitializedClass();
		if (!class) return;

		TsumugiReport(@"%s was used before it could be watched", class_getName(class));
		TsumugiFinished = YES;
		TsumugiKept();
	});
}

static void TsumugiWatchAdded(const struct mach_header *header, intptr_t slide) {
	if (TsumugiStarting || TsumugiFinished || TsumugiWorking) return;

	@autoreleasepool {
		if (TsumugiSystemClasses) {
			TsumugiWorking = YES;
			TsumugiWatchImage((const TsumugiHeader *)header);
			TsumugiWorking = NO;
		} else if (!TsumugiSystem && (TsumugiSystem = TsumugiFindImage(TsumugiFramework.UTF8String))) {
			TsumugiWatchLater();
		}
	}
}

Class TsumugiUsedClass(Class class) {
	if (TsumugiWorking || !TsumugiSystemClasses) return class;

	if (!TsumugiFinished) {
		if (!CFSetContainsValue(TsumugiSystemClasses, class)) return class;
		TsumugiUse(class);
	}

	return TsumugiSwitched ? TsumugiCurrentClass(class) : class;
}

Class TsumugiFoundClass(Class class) {
	if (!TsumugiFramework) return TsumugiCurrentClass(class);
	if (TsumugiWorking || !TsumugiSystemClasses) return class;
	if (TsumugiFinished) return TsumugiSwitched ? TsumugiCurrentClass(class) : class;

	if (CFSetContainsValue(TsumugiSystemClasses, class)) {
		TsumugiWorking = YES;
		TsumugiWatch(class);
		TsumugiWorking = NO;
	}

	return class;
}

void TsumugiWaitForFirstUse(NSString *framework, BOOL (^load)(void), void (^kept)(void)) {
	TsumugiFramework = [framework copy];
	TsumugiLoad = [load copy];
	TsumugiKept = [kept copy];
	TsumugiWatched = CFDictionaryCreateMutable(NULL, 0, NULL, NULL);
	TsumugiStandIns = CFDictionaryCreateMutable(NULL, 0, NULL, NULL);
	TsumugiExtended = CFDictionaryCreateMutable(NULL, 0, NULL, NULL);

	TsumugiSystem = TsumugiFindImage(framework.UTF8String);
	if (TsumugiSystem) TsumugiWatchLoadedImages();
	TsumugiReport(@"watching %ld classes", CFDictionaryGetCount(TsumugiWatched));

	TsumugiStarting = YES;
	_dyld_register_func_for_add_image(TsumugiWatchAdded);
	TsumugiStarting = NO;

	Class class = TsumugiInitializedClass();
	if (class) TsumugiUse(class);
}
