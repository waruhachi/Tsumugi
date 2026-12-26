#import "TsumugiPreferences.h"

static id (*TsumugiPreferencesInit)(id preferences, SEL selector);

BOOL TsumugiUsesGPUProcess(void) {
	if (@available(iOS 17, *)) return YES;

#if DEBUG
	return !access([TsumugiSiblingPath(@"../GPUProcess") fileSystemRepresentation], F_OK);
#else
	return NO;
#endif
}

// Only used with a GPU process. Without one, a video can't fill the screen while this is on.
static NSString *const TsumugiBlockLayerRehosting = @"BlockMediaLayerRehostingInWebContentProcess";

static NSString *const TsumugiPasskeys = @"WebAuthenticationEnabled";

// iOS 17.4's way to ask for a passkey. It ends the app when its classes are missing, and the older way still works.
static NSString *const TsumugiNewPasskeys = @"WebAuthenticationASEnabled";

// These can't draw WebGL without a GPU process, and WebKit fixed several memory bugs in them after iOS 17.
static NSString *const TsumugiOffscreenCanvas = @"OffscreenCanvasEnabled";
static NSString *const TsumugiOffscreenCanvasInWorkers = @"OffscreenCanvasInWorkersEnabled";

// This WebKit describes WebM sound in a way iOS only reads from version 17. YouTube on iPad picks Opus when it can, and then never starts.
static NSString *const TsumugiOpus = @"OpusDecoderEnabled";
static NSString *const TsumugiVorbis = @"VorbisDecoderEnabled";

// Without a GPU process the app has to run the camera itself, because page processes can't see one.
static NSString *const TsumugiCamera = @"CaptureVideoInUIProcessEnabled";

// Apple left this off in iOS 17 because the animation was missing. Some sites don't open without it, and what is there changes the page at once.
static NSString *const TsumugiViewTransitions = @"ViewTransitionsEnabled";

static NSString *const TsumugiWebGL = @"WebGLEnabled";
static NSString *const TsumugiCalls = @"PeerConnectionEnabled";

static BOOL TsumugiUserTurnedOff(NSString *key) {
	NSString *setting = @{TsumugiWebGL: TSUMUGI_SETTING_WEBGL, TsumugiCalls: TSUMUGI_SETTING_CALLS}[key];
	return setting && !TsumugiSettingIsOn(TsumugiCurrentSettings(), setting, YES);
}

static BOOL TsumugiMustStayOff(NSString *key) {
	if (TsumugiUserTurnedOff(key)) return YES;

	// Before iOS 16 the system refuses our passkey requests, and on iOS 15 they crash the app.
	BOOL passkeys = NO;
	if (@available(iOS 16, *)) passkeys = YES;
	if (!passkeys && [key isEqualToString:TsumugiPasskeys]) return YES;

	BOOL sound = NO;
	if (@available(iOS 17, *)) sound = YES;
	if (!sound && [@[TsumugiOpus, TsumugiVorbis] containsObject:key]) return YES;

	if (!TsumugiUsesGPUProcess() && ([key containsString:@"GPUProcess"] || [key isEqualToString:TsumugiBlockLayerRehosting])) return YES;

	return [@[@"ManagedMediaSourceEnabled", TsumugiOffscreenCanvas, TsumugiOffscreenCanvasInWorkers, TsumugiNewPasskeys] containsObject:key];
}

static BOOL TsumugiMustStayOn(NSString *key) {
	if ([key isEqualToString:TsumugiViewTransitions]) return YES;

	return !TsumugiUsesGPUProcess() && [key isEqualToString:TsumugiCamera];
}

static void TsumugiSetFeatures(id<TsumugiPreferences> preferences) {
	Class class = object_getClass(preferences);

	for (id<TsumugiFeature> feature in [class _internalDebugFeatures])
		if (TsumugiMustStayOff([feature key]) || TsumugiMustStayOn([feature key])) [preferences _setEnabled:TsumugiMustStayOn([feature key]) forInternalDebugFeature:feature];
	for (id<TsumugiFeature> feature in [class _experimentalFeatures])
		if (TsumugiMustStayOff([feature key])) [preferences _setEnabled:NO forExperimentalFeature:feature];

	void *image = TsumugiOpenLibrary("/System/Library/Frameworks/WebKit.framework/WebKit", RTLD_NOW);
	void (*setValue)(id, bool, void *) = image ? dlsym(image, "WKPreferencesSetBoolValueForKeyForTesting") : NULL;
	void *(*createString)(CFStringRef) = image ? dlsym(image, "WKStringCreateWithCFString") : NULL;
	void (*release)(void *) = image ? dlsym(image, "WKRelease") : NULL;
	if (!setValue || !createString || !release) return;

	// ManagedMediaSourceEnabled: iPhones got it in iOS 17, and it accepts no format on iOS 16. Sites that find it stop using what works.
	for (NSString *key in @[TsumugiViewTransitions, TsumugiCamera, TsumugiWebGL, TsumugiCalls, @"ManagedMediaSourceEnabled", TsumugiBlockLayerRehosting, TsumugiOffscreenCanvas, TsumugiOffscreenCanvasInWorkers, TsumugiPasskeys, TsumugiNewPasskeys, TsumugiOpus, TsumugiVorbis, @"UseGPUProcessForMediaEnabled", @"WebRTCPlatformCodecsInGPUProcessEnabled", @"UseGPUProcessForDisplayCapture", @"CaptureVideoInGPUProcessEnabled", @"CaptureAudioInGPUProcessEnabled"]) {
		BOOL on = TsumugiMustStayOn(key);
		if (!on && !TsumugiMustStayOff(key)) continue;

		void *string = createString((__bridge CFStringRef)key);
		setValue(preferences, on, string);
		release(string);
	}
}

static id TsumugiPreferencesStart(id preferences, SEL selector) {
	preferences = TsumugiPreferencesInit(preferences, selector);
	if (!preferences) return nil;

	TsumugiSetFeatures(preferences);

	return preferences;
}

// Safari sets every feature to its own default, which would undo these.
static void TsumugiKeepFeatures(Class class) {
	for (NSString *name in @[@"_setEnabled:forFeature:", @"_setEnabled:forInternalDebugFeature:", @"_setEnabled:forExperimentalFeature:"]) {
		SEL selector = NSSelectorFromString(name);
		Method method = class_getInstanceMethod(class, selector);
		if (!method) continue;

		void (*original)(id, SEL, BOOL, id) = (void (*)(id, SEL, BOOL, id))method_getImplementation(method);
		method_setImplementation(method, imp_implementationWithBlock(^(id preferences, BOOL enabled, id<TsumugiFeature> feature) {
			original(preferences, selector, TsumugiMustStayOn([feature key]) || (enabled && !TsumugiMustStayOff([feature key])), feature);
		}));
	}

	SEL selector = @selector(_setWebGLEnabled:);
	Method method = class_getInstanceMethod(class, selector);
	if (!method) return;

	void (*original)(id, SEL, BOOL) = (void (*)(id, SEL, BOOL))method_getImplementation(method);
	method_setImplementation(method, imp_implementationWithBlock(^(id preferences, BOOL enabled) {
		original(preferences, selector, enabled && !TsumugiUserTurnedOff(TsumugiWebGL));
	}));
}

static const struct mach_header_64 *TsumugiHeader(const char *library) {
	for (uint32_t index = 0; index < _dyld_image_count(); index++) {
		const char *path = _dyld_get_image_name(index);
		const char *name = path ? strrchr(path, '/') : NULL;
		if (name && !strcmp(name + 1, library)) return (const struct mach_header_64 *)_dyld_get_image_header(index);
	}

	return NULL;
}

// Apple's WebKit has classes of the same names, so ours are taken from our own image.
Class TsumugiImageClass(const char *library, const char *name) {
	const struct mach_header_64 *header = TsumugiHeader(library);
	if (!header) return Nil;

	for (NSString *segment in @[@"__DATA_CONST", @"__DATA", @"__DATA_DIRTY"]) {
		unsigned long size = 0;
		Class *classes = (Class *)(void *)getsectiondata(header, segment.UTF8String, "__objc_classlist", &size);

		for (unsigned long index = 0; classes && index < size / sizeof(Class); index++)
			if (!strcmp(class_getName(classes[index]), name)) return classes[index];
	}

	return Nil;
}

Class TsumugiOwnClass(const char *name) {
	return TsumugiImageClass("TsumugiWebKit.dylib", name);
}

void TsumugiPreparePreferences(void) {
	Class class = TsumugiPreferencesInit ? Nil : TsumugiOwnClass("WKPreferences");
	if (!class) return;

	Method method = class_getInstanceMethod(class, @selector(init));
	TsumugiPreferencesInit = (id (*)(id, SEL))method_getImplementation(method);
	class_replaceMethod(class, @selector(init), (IMP)TsumugiPreferencesStart, method_getTypeEncoding(method));
	TsumugiKeepFeatures(class);
}

__attribute__((constructor)) static void TsumugiPreferencesLibraryStart(void) {
	TsumugiPreparePreferences();
}
