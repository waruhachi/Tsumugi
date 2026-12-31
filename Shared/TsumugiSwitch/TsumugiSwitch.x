#import "TsumugiSwitch.h"

// In instructions. No hooking library changes more than this at the start of a function.
enum { TsumugiLongestPatch = 5 };

%group TsumugiNames

%hookf(Class, NSClassFromString, NSString *name) {
	Class class = %orig;
	return TsumugiFoundClass(class);
}

%end

// Apps change WebKit's methods with these, often before they show a web view.
%group TsumugiRuntime

%hookf(Method, class_getInstanceMethod, Class class, SEL selector) {
	return %orig(TsumugiUsedClass(class), selector);
}

%hookf(Method, class_getClassMethod, Class class, SEL selector) {
	return %orig(TsumugiUsedClass(class), selector);
}

%hookf(IMP, class_getMethodImplementation, Class class, SEL selector) {
	return %orig(TsumugiUsedClass(class), selector);
}

%hookf(BOOL, class_addMethod, Class class, SEL selector, IMP implementation, const char *types) {
	return %orig(TsumugiUsedClass(class), selector, implementation, types);
}

%hookf(IMP, class_replaceMethod, Class class, SEL selector, IMP implementation, const char *types) {
	return %orig(TsumugiUsedClass(class), selector, implementation, types);
}

%hookf(Class, objc_allocateClassPair, Class superclass, const char *name, size_t extraBytes) {
	return %orig(TsumugiUsedClass(superclass), name, extraBytes);
}

%end

// iOS 16's own libraries still use these methods, which later versions of WebKit no longer have.
%group TsumugiRemovedMethods

%hook _WKWebsiteDataStoreConfiguration

%new(v@:@)
- (void)setPrivateClickMeasurementStorageDirectory:(NSURL *)directory {
}

%end

%hook _WKAuthenticationExtensionsClientInputs

%new(v@:B)
- (void)setGoogleLegacyAppidSupport:(BOOL)supported {
}

%end

// iOS 16's frame tree nodes were frames themselves. Later ones hold the frame in "info".
%hook _WKFrameTreeNode

%new(B@:)
- (BOOL)isMainFrame {
	return [(_WKFrameTreeNode *)self info].isMainFrame;
}

%new(@@:)
- (NSURLRequest *)request {
	return [(_WKFrameTreeNode *)self info].request;
}

%new(@@:)
- (WKSecurityOrigin *)securityOrigin {
	return [(_WKFrameTreeNode *)self info].securityOrigin;
}

%new(@@:)
- (WKWebView *)webView {
	return [(_WKFrameTreeNode *)self info].webView;
}

%new(@@:)
- (_WKFrameHandle *)_handle {
	return [(_WKFrameTreeNode *)self info]._handle;
}

%new(@@:^{_NSZone=})
- (id)copyWithZone:(NSZone *)zone {
	return [self retain];
}

%new(@@:)
- (_WKFrameHandle *)_parentFrameHandle {
	return [(_WKFrameTreeNode *)self info]._parentFrameHandle;
}

%end

%end

static void TsumugiAddRemovedMethods(void) {
	Class configuration = TsumugiCurrentClass(%c(_WKWebsiteDataStoreConfiguration));
	Class inputs = TsumugiCurrentClass(%c(_WKAuthenticationExtensionsClientInputs));
	Class frameTreeNode = TsumugiCurrentClass(%c(_WKFrameTreeNode));

	%init(TsumugiRemovedMethods, _WKWebsiteDataStoreConfiguration = configuration, _WKAuthenticationExtensionsClientInputs = inputs, _WKFrameTreeNode = frameTreeNode);
}

// Writes the branch, and with it the code after it as it was before any patch.
static BOOL TsumugiBranch(void *target, void *stand, const uint32_t *code, size_t count) {
	char *from = ptrauth_strip(target, ptrauth_key_function_pointer);
	char *to = ptrauth_strip(stand, ptrauth_key_function_pointer);
	ptrdiff_t distance = to - from;
	if (distance >= 0x8000000 || distance < -0x8000000) return NO;

	uint32_t patch[TsumugiLongestPatch];
	memcpy(patch, code, count * sizeof *code);
	patch[0] = 0x14000000 | ((uint32_t)(distance / 4) & 0x3FFFFFF);
	MSHookMemory(from, patch, count * sizeof *patch);

	return YES;
}

BOOL TsumugiHookShortFunction(void *target, void *stand, void *replacement, void **original) {
	if (!target || !stand || !replacement) return NO;

	uint32_t code[TsumugiLongestPatch];
	memcpy(code, ptrauth_strip(target, ptrauth_key_function_pointer), sizeof code);

	// Hooking libraries know how to keep the original callable. The patch they make for that is replaced right after.
	if (original) MSHookFunction(target, replacement, original);
	MSHookFunction(stand, replacement, NULL);

	return TsumugiBranch(target, stand, code, original ? TsumugiLongestPatch : 1);
}

static Class (*TsumugiSystemLookUp)(const char *name);

// objc_getClass and objc_lookUpClass do the same thing. Both go through objc_getRequiredClass, which nothing uses.
static Class TsumugiGetClass(const char *name) {
	Class class = TsumugiSystemLookUp(name);
	return TsumugiFoundClass(class);
}

static void TsumugiFindNames(void) {
	%init(TsumugiNames);

	void *stand = dlsym(RTLD_DEFAULT, "objc_getRequiredClass");
	BOOL switched = TsumugiHookShortFunction((void *)objc_lookUpClass, stand, (void *)TsumugiGetClass, (void **)&TsumugiSystemLookUp);
	uint32_t code = 0;
	if (switched) switched = TsumugiBranch((void *)objc_getClass, stand, &code, 1);
	if (!switched) TsumugiReport(@"class names not switched");
}

BOOL TsumugiSwitchStart(const char *directory, NSArray<NSString *> *frameworks, void (^found)(void)) {
	if (!TsumugiPrepareClasses(directory, frameworks)) return NO;

	TsumugiKeepFormObjects();
	TsumugiSwitchLoadedImages(found);
	TsumugiAddRemovedMethods();
	TsumugiFindNames();

	return YES;
}

void TsumugiSwitchOnFirstUse(const char *directory, NSString *framework, void (^switched)(void)) {
	NSString *folder = @(directory);

	TsumugiWaitForFirstUse(framework, ^BOOL {
		if (!TsumugiPrepareClasses(folder.fileSystemRepresentation, @[framework])) return NO;

		TsumugiAddRemovedMethods();
		switched();
		return YES;
	});

	TsumugiFindNames();
	%init(TsumugiRuntime);
}
