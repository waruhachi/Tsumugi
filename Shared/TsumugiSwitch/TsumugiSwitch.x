#import "TsumugiSwitch.h"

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

static BOOL TsumugiBranch(void *target, void *stand) {
	uint32_t *from = ptrauth_strip(target, ptrauth_key_function_pointer);
	uint32_t *to = ptrauth_strip(stand, ptrauth_key_function_pointer);
	uint32_t branch;
	if (!TsumugiMakeBranch(from, to, &branch)) return NO;

	MSHookMemory(from, &branch, sizeof branch);
	return YES;
}

BOOL TsumugiHookShortFunction(void *target, void *stand, void *replacement, void **original) {
	if (!target || !stand || !replacement) return NO;

	// The hook only uses the start of the longer function. What comes after it never runs again and has room for the copy.
	uint32_t *room = (uint32_t *)ptrauth_strip(stand, ptrauth_key_function_pointer) + TsumugiLongestPatch;
	uint32_t copy[TsumugiLongestPatch];
	size_t length = 0;
	if (original) {
		length = TsumugiCopyShortFunction(ptrauth_strip(target, ptrauth_key_function_pointer), room, copy);
		if (!length) return NO;
	}

	MSHookFunction(stand, replacement, NULL);
	if (original) {
		MSHookMemory(room, copy, length * sizeof *copy);
		*original = ptrauth_sign_unauthenticated((void *)room, ptrauth_key_function_pointer, 0);
	}

	return TsumugiBranch(target, stand);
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
	if (switched) switched = TsumugiBranch((void *)objc_getClass, stand);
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

void TsumugiSwitchOnFirstUse(const char *directory, NSString *framework, void (^switched)(void), void (^kept)(void)) {
	NSString *folder = @(directory);

	TsumugiWaitForFirstUse(framework, ^BOOL {
		if (!TsumugiPrepareClasses(folder.fileSystemRepresentation, @[framework])) return NO;

		TsumugiAddRemovedMethods();
		switched();
		return YES;
	}, kept);

	TsumugiFindNames();
	%init(TsumugiRuntime);
}
