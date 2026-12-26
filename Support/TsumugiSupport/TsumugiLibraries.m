#import "TsumugiLibraries.h"

NSString *TsumugiSiblingPath(NSString *name) {
	static NSString *directory;
	static dispatch_once_t once;
	dispatch_once(&once, ^{
		Dl_info info;
		if (dladdr((const void *)TsumugiOpenLibrary, &info)) directory = [@(info.dli_fname) stringByDeletingLastPathComponent];
	});

	return [directory stringByAppendingPathComponent:name];
}

NSDictionary<NSString *, id> *TsumugiCurrentSettings(void) {
	static NSDictionary<NSString *, id> *settings;
	static dispatch_once_t once;
	dispatch_once(&once, ^{
		settings = TsumugiReadSettings(TsumugiSiblingPath(@"").stringByDeletingLastPathComponent);
	});

	return settings;
}

static NSString *TsumugiReplacement(const char *path) {
	NSString *original = @(path);
	if (![original hasPrefix:@"/System/"]) return nil;

	return @{
		@"JavaScriptCore": @"TsumugiJavaScriptCore.dylib",
		@"WebCore": @"TsumugiWebCore.dylib",
		@"WebGPU": @"TsumugiWebGPU.dylib",
		@"WebInspector": @"TsumugiWebInspector.dylib",
		@"WebKit": @"TsumugiWebKit.dylib",
		@"WebKitLegacy": @"TsumugiWebKitLegacy.dylib",
		@"libANGLE-shared.dylib": @"TsumugiANGLE.dylib",
		@"libwebrtc.dylib": @"TsumugiWebRTC.dylib",
	}[original.lastPathComponent];
}

void *TsumugiOpenLibrary(const char *path, int mode) {
	NSString *replacement = path ? TsumugiReplacement(path) : nil;
	void *image = dlopen(replacement ? TsumugiSiblingPath(replacement).fileSystemRepresentation : path, mode);
	if (image) {
		TsumugiAddMissingMethods();
		TsumugiPreparePreferences();
		TsumugiPrepareUserAgent();
		TsumugiPrepareVideoOutput();
		TsumugiPrepareGraphicsFrames();
	}

	return image;
}

void *TsumugiBundleFunction(CFBundleRef bundle, CFStringRef name) {
	CFStringRef identifier = bundle ? CFBundleGetIdentifier(bundle) : NULL;
	if (!identifier || !CFEqual(identifier, CFSTR("com.apple.WebKit"))) return CFBundleGetFunctionPointerForName(bundle, name);

	void *image = dlopen(TsumugiSiblingPath(@"TsumugiWebKit.dylib").fileSystemRepresentation, RTLD_NOW);
	return image ? dlsym(image, ((__bridge NSString *)name).UTF8String) : NULL;
}

// iOS's own WebCore doesn't have the texts that were added later. Ours are next to this library.
CFStringRef TsumugiLocalizedString(CFBundleRef bundle, CFStringRef key, CFStringRef value, CFStringRef table) {
	static CFBundleRef texts;
	static dispatch_once_t once;
	dispatch_once(&once, ^{
		NSString *directory = [TsumugiSiblingPath(@"") stringByStandardizingPath];
		texts = CFBundleCreate(NULL, (__bridge CFURLRef)[NSURL fileURLWithPath:directory isDirectory:YES]);
	});

	CFStringRef identifier = bundle ? CFBundleGetIdentifier(bundle) : NULL;
	if (!texts || !identifier || !CFEqual(identifier, CFSTR("com.apple.WebCore"))) return CFBundleCopyLocalizedString(bundle, key, value, table);

	CFStringRef missing = CFSTR("TsumugiMissing");
	CFStringRef text = CFBundleCopyLocalizedString(texts, key, missing, table);
	if (text && !CFEqual(text, missing)) return text;

	if (text) CFRelease(text);
	return CFBundleCopyLocalizedString(bundle, key, value, table);
}

// The helpers can only be reached once Apple's WebKit is loaded. xpc_add_bundle isn't enough.
static void TsumugiRegisterServices(void) {
	static dispatch_once_t once;
	dispatch_once(&once, ^{
		dlopen("/System/Library/Frameworks/WebKit.framework/WebKit", RTLD_NOW | RTLD_LOCAL);
	});
}

static void TsumugiMarkBootstrap(xpc_object_t bootstrap) {
	xpc_dictionary_set_string(bootstrap, "Tsumugi", "17");

#if DEBUG
	const char *report = getenv("TSUMUGI_REPORT");
	if (report) xpc_dictionary_set_string(bootstrap, "TsumugiReport", report);
#endif
}

void TsumugiSetBootstrap(xpc_connection_t connection, xpc_object_t bootstrap) {
	TsumugiRegisterServices();
	TsumugiMarkBootstrap(bootstrap);
	if (!TsumugiUsesGPUProcess()) TsumugiAddMedia(connection, bootstrap);

	xpc_connection_set_bootstrap(connection, bootstrap);
}

xpc_connection_t TsumugiCreateHelperConnection(NSString *service) {
	TsumugiRegisterServices();
	xpc_connection_t connection = xpc_connection_create(service.UTF8String, NULL);
	if (!connection) return nil;

	xpc_object_t bootstrap = xpc_dictionary_create(NULL, NULL, 0);
	_CFBundleSetupXPCBootstrap(bootstrap);
	TsumugiMarkBootstrap(bootstrap);
	if (!TsumugiUsesGPUProcess()) TsumugiAddMedia(connection, bootstrap);
	xpc_connection_set_bootstrap(connection, bootstrap);

	return connection;
}

// Many attacks on WebKit need the compiler that turns scripts into machine code. WebKit asks this while a page's process starts, and without the compiler that process can't get JIT memory later either.
// The answer comes from a file only root can change, never from the app that opened the page.
bool TsumugiDictionaryBool(xpc_object_t dictionary, const char *key) {
	if (strcmp(key, "disable-jit") || ![NSProcessInfo.processInfo.processName containsString:@"WebContent"]) return xpc_dictionary_get_bool(dictionary, key);

	return !TsumugiSettingText(TsumugiCurrentSettings(), TSUMUGI_SETTING_COMPILER);
}

// Selectors the converter gave a slot of their own. The runtime only registers those in __objc_selrefs.
static void TsumugiRegisterSelectors(const struct mach_header *header, intptr_t slide) {
	unsigned long size = 0;
	void ***slots = (void ***)getsectiondata((const struct mach_header_64 *)header, "__DATA", "__tsumugi_selfix", &size);
	if (!slots) return;

	for (unsigned long index = 0; index < size / sizeof(void *); index++) {
		void **slot = slots[index];
		*slot = (void *)sel_registerName((const char *)*slot);
	}
}

// JavaScriptCore takes its options from the environment when it is first used.
static void TsumugiApplyEngineOptions(void) {
	NSDictionary<NSString *, id> *settings = TsumugiCurrentSettings();
	BOOL full = [TsumugiSettingText(settings, TSUMUGI_SETTING_COMPILER) isEqualToString:TSUMUGI_COMPILER_FULL];

	if (!full) {
		setenv("JSC_useDFGJIT", "false", 1);
		setenv("JSC_useFTLJIT", "false", 1);
		setenv("JSC_useRegExpJIT", "false", 1);
	}

	if (!full || !TsumugiSettingIsOn(settings, TSUMUGI_SETTING_WEBASSEMBLY, NO)) setenv("JSC_useWebAssembly", "false", 1);
}

__attribute__((constructor)) static void TsumugiLibrariesStart(void) {
	TsumugiApplyEngineOptions();
	_dyld_register_func_for_add_image(TsumugiRegisterSelectors);
}
