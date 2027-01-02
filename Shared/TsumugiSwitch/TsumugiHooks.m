#import "TsumugiHooks.h"

@interface TsumugiHook : NSObject
@property (nonatomic, assign) Class target;
@property (nonatomic, assign) Method method;
@property (nonatomic, assign) const void *code;
@property (nonatomic, assign) const void *original;
@property (nonatomic, assign) IMP replacement;
@end

@implementation TsumugiHook
@end

static const void *TsumugiCode(IMP implementation) {
	return ptrauth_strip((void *)implementation, ptrauth_key_function_pointer);
}

// On arm64e the runtime signs its pointers to methods as well.
static const void *TsumugiEntry(Method method) {
	return (const void *)((uintptr_t)ptrauth_strip((void *)method, ptrauth_key_process_dependent_data) & ~(uintptr_t)3);
}

// Since iOS 14 libraries store a method as three offsets, and the runtime marks a pointer to one with a 1. It keeps changed code somewhere else, so the last offset still leads to the code the library came with.
static const void *TsumugiFirstCode(Method method) {
	if (((uintptr_t)method & 3) != 1) return NULL;

	const int32_t *offset = (const int32_t *)TsumugiEntry(method) + 2;
	return (const uint8_t *)offset + *offset;
}

BOOL TsumugiIsForwarder(const void *code) {
	return code == TsumugiCode((IMP)_objc_msgForward) || TsumugiContains(&__dso_handle, code);
}

BOOL TsumugiIsReplaced(Method method, const TsumugiHeader *framework) {
	const void *first = TsumugiFirstCode(method);
	return first && first != TsumugiCode(method_getImplementation(method)) && TsumugiContains(framework, TsumugiEntry(method));
}

// class_getInstanceMethod asks the class when it finds nothing, and that would count as a use.
static Method TsumugiFindMethod(Class class, SEL selector) {
	Method found = NULL;
	for (Class current = class; current && !found; current = class_getSuperclass(current)) {
		unsigned int count = 0;
		Method *methods = class_copyMethodList(current, &count);
		for (unsigned int index = 0; index < count && !found; index++)
			if (method_getName(methods[index]) == selector) found = methods[index];
		free(methods);
	}

	return found;
}

// A hook on a method the class only inherits is added to it, and its original is the parent's method. When that one is a hook too, it gets moved by itself.
static const void *TsumugiInheritedCode(Class class, TsumugiHook *hook, const TsumugiHeader *framework) {
	Method inherited = TsumugiFindMethod(class_getSuperclass(class), method_getName(hook.method));
	if (!inherited) return NULL;

	Dl_info info;
	const void *code = TsumugiCode(method_getImplementation(inherited));
	BOOL system = TsumugiContains(framework, code) || (dladdr(code, &info) && ((const TsumugiHeader *)info.dli_fbase)->flags & MH_DYLIB_IN_CACHE);
	return system ? code : TsumugiCode(hook.replacement);
}

// Methods from categories are left to TsumugiClasses.m, unless a tweak exchanged them with one of the framework's.
static BOOL TsumugiIsFromCategory(Method method, const void *code, const TsumugiHeader *framework) {
	Dl_info info;
	return !TsumugiContains(framework, code) && dladdr(TsumugiEntry(method), &info);
}

static void TsumugiCollectHooks(Class class, Class target, const TsumugiHeader *framework, NSMutableArray<TsumugiHook *> *hooks) {
	unsigned int count = 0;
	Method *methods = class_copyMethodList(class, &count);

	for (unsigned int index = 0; index < count; index++) {
		Method method = methods[index];
		const void *code = TsumugiCode(method_getImplementation(method));
		const void *first = TsumugiFirstCode(method);
		if (code == first || method_getName(method) == @selector(initialize) || TsumugiIsForwarder(code)) continue;

		BOOL replaced = TsumugiContains(framework, TsumugiEntry(method));
		if (replaced ? !first : TsumugiIsFromCategory(method, code, framework)) continue;

		Method current = TsumugiFindMethod(target, method_getName(method));
		TsumugiHook *hook = [[TsumugiHook new] autorelease];
		hook.target = target;
		hook.method = method;
		hook.code = code;
		hook.replacement = current ? method_getImplementation(current) : NULL;
		hook.original = replaced ? first : TsumugiInheritedCode(class, hook, framework);
		[hooks addObject:hook];
	}

	free(methods);
}

// Methods of the framework that share their code can't be told apart any more, so those are left out.
static NSDictionary<NSValue *, NSValue *> *TsumugiOriginals(NSArray<TsumugiHook *> *hooks) {
	NSMutableDictionary<NSValue *, NSValue *> *originals = [NSMutableDictionary dictionary];
	NSMutableSet<NSValue *> *shared = [NSMutableSet set];

	for (TsumugiHook *hook in hooks) {
		if (!hook.original || !hook.replacement || hook.original == TsumugiCode(hook.replacement)) continue;

		NSValue *original = [NSValue valueWithPointer:hook.original];
		NSValue *replacement = [NSValue valueWithPointer:(const void *)hook.replacement];
		if (originals[original] && ![originals[original] isEqual:replacement]) [shared addObject:original];
		originals[original] = replacement;
	}

	[originals removeObjectsForKeys:shared.allObjects];
	return originals;
}

// An app's own libraries start after this one, so only one that has hooks here can keep originals.
static BOOL TsumugiKeepsOriginals(const TsumugiHeader *header, const char *path, NSString *app, NSArray<TsumugiHook *> *hooks) {
	if (!header || !path || header == &__dso_handle || header->flags & MH_DYLIB_IN_CACHE) return NO;

	for (TsumugiHook *hook in hooks)
		if (TsumugiContains(header, hook.code)) return YES;

	BOOL belongsToApp = [app.pathExtension isEqualToString:@"app"] && [@(path) containsString:app];
	return header->filetype != MH_EXECUTE && !belongsToApp;
}

static void TsumugiFindPlaces(const TsumugiHeader *header, CFSetRef wanted, NSMutableDictionary<NSValue *, NSMutableArray<NSValue *> *> *places) {
	unsigned long size = 0;
	void **words = (void **)(void *)getsegmentdata(header, "__DATA", &size);

	for (unsigned long index = 0; words && index < size / sizeof(void *); index++) {
		if (!words[index] || !CFSetContainsValue(wanted, words[index])) continue;

		NSValue *original = [NSValue valueWithPointer:TsumugiCode((IMP)words[index])];
		if (!places[original]) places[original] = [NSMutableArray array];
		[places[original] addObject:[NSValue valueWithPointer:&words[index]]];
	}
}

// Tweaks normally have a variable for each original.
static NSDictionary<NSValue *, NSArray<NSValue *> *> *TsumugiPlaces(NSArray<TsumugiHook *> *hooks, NSDictionary<NSValue *, NSValue *> *originals) {
	CFMutableSetRef wanted = CFSetCreateMutable(NULL, 0, NULL);
	for (NSValue *original in originals) {
		CFSetAddValue(wanted, original.pointerValue);
		CFSetAddValue(wanted, ptrauth_sign_unauthenticated(original.pointerValue, ptrauth_key_function_pointer, 0));
	}

	NSString *app = NSBundle.mainBundle.bundlePath.stringByStandardizingPath;
	NSMutableDictionary<NSValue *, NSMutableArray<NSValue *> *> *places = [NSMutableDictionary dictionary];
	for (uint32_t index = 0; index < _dyld_image_count(); index++) {
		const TsumugiHeader *header = (const TsumugiHeader *)_dyld_get_image_header(index);
		if (TsumugiKeepsOriginals(header, _dyld_get_image_name(index), app, hooks)) TsumugiFindPlaces(header, wanted, places);
	}

	CFRelease(wanted);
	return places;
}

// Returns the originals that lead to our methods from here on. One that was exchanged is a method itself and needs no variable.
static NSSet<NSValue *> *TsumugiMoveOriginals(NSArray<TsumugiHook *> *hooks, NSDictionary<NSValue *, NSValue *> *originals, const TsumugiHeader *framework) {
	NSMutableSet<NSValue *> *moved = [NSMutableSet set];
	for (TsumugiHook *hook in hooks) {
		NSValue *code = [NSValue valueWithPointer:hook.code];
		if (originals[code]) [moved addObject:code];
	}

	NSDictionary<NSValue *, NSArray<NSValue *> *> *places = TsumugiPlaces(hooks, originals);
	for (NSValue *original in places) {
		// Outside the framework the same original can also belong to a hook on another class, which still needs it.
		if (!TsumugiContains(framework, original.pointerValue) && places[original].count > 1) continue;

		void *replacement = originals[original].pointerValue;
		BOOL written = YES;
		for (NSValue *place in places[original]) {
			void **slot = place.pointerValue;
			written &= TsumugiWrite(slot, *slot == original.pointerValue ? (void *)TsumugiCode((IMP)replacement) : replacement);
		}

		if (written) [moved addObject:original];
	}

	return moved;
}

static BOOL TsumugiMoveHook(TsumugiHook *hook, NSDictionary<NSValue *, NSValue *> *originals, NSSet<NSValue *> *moved, const TsumugiHeader *framework) {
	SEL selector = method_getName(hook.method);
	const char *types = method_getTypeEncoding(hook.method);
	IMP implementation = method_getImplementation(hook.method);

	if (TsumugiContains(framework, hook.code)) {
		implementation = (IMP)originals[[NSValue valueWithPointer:hook.code]].pointerValue;
		if (!implementation) return NO;
	}

	if (!hook.original) return class_addMethod(hook.target, selector, implementation, types);
	if (!hook.replacement) return NO;
	if (hook.original != TsumugiCode(hook.replacement) && ![moved containsObject:[NSValue valueWithPointer:hook.original]]) return NO;

	class_replaceMethod(hook.target, selector, implementation, types);
	return YES;
}

void TsumugiMoveHooks(CFDictionaryRef classes, const TsumugiHeader *framework) {
	CFIndex count = CFDictionaryGetCount(classes);
	const void **pairs = malloc(2 * count * sizeof *pairs);
	CFDictionaryGetKeysAndValues(classes, pairs, pairs + count);

	NSMutableArray<TsumugiHook *> *hooks = [NSMutableArray array];
	for (CFIndex index = 0; index < count; index++)
		if (TsumugiContains(framework, pairs[index])) TsumugiCollectHooks((Class)pairs[index], (Class)pairs[count + index], framework, hooks);
	free(pairs);

	TsumugiReport(@"%ld hooks from before", hooks.count);
	if (!hooks.count) return;

	NSDictionary<NSValue *, NSValue *> *originals = TsumugiOriginals(hooks);
	NSSet<NSValue *> *moved = TsumugiMoveOriginals(hooks, originals, framework);
	for (TsumugiHook *hook in hooks) {
		BOOL done = TsumugiMoveHook(hook, originals, moved, framework);
		if (!done) TsumugiReport(@"%s %s stays behind", class_getName(hook.target), sel_getName(method_getName(hook.method)));
	}
}
