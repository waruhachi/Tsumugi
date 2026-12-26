#import "TsumugiFunctions.h"

static uint32_t (*TsumugiCurrentTypeID)(const void *object);
static uint32_t TsumugiSystemStringType;
static uint32_t TsumugiCurrentStringType;

// WKStringGetTypeID is too short to hook, so its caller is given the number it compares with.
%group TsumugiTypes

%hookf(uint32_t, WKGetTypeID, const void *object) {
	uint32_t type = TsumugiCurrentTypeID(object);
	if (type == TsumugiCurrentStringType) return TsumugiSystemStringType;

	return type == TsumugiSystemStringType ? TsumugiCurrentStringType : type;
}

%end

static void TsumugiSwitchTypes(void *system, void *current) {
	uint32_t (*systemStringType)(void) = dlsym(system, "WKStringGetTypeID");
	uint32_t (*currentStringType)(void) = dlsym(current, "WKStringGetTypeID");
	void *typeID = dlsym(system, "WKGetTypeID");
	TsumugiCurrentTypeID = dlsym(current, "WKGetTypeID");
	if (!systemStringType || !currentStringType || !typeID || !TsumugiCurrentTypeID) return;

	TsumugiSystemStringType = systemStringType();
	TsumugiCurrentStringType = currentStringType();
	%init(TsumugiTypes, WKGetTypeID = typeID);
}

static void TsumugiSwitchShortFunction(void *system, void *current, const char *name, const char *unused) {
	if (!TsumugiHookShortFunction(dlsym(system, name), dlsym(system, unused), dlsym(current, name), NULL)) TsumugiReport(@"%s not switched", name);
}

// Each one hands over to the same function in our library, so there's nothing for %hookf to wrap.
static void TsumugiSwitchNamedFunctions(void *system, void *current, const char *const *names, size_t count) {
	for (size_t index = 0; index < count; index++) {
		void *original = dlsym(system, names[index]);
		void *replacement = dlsym(current, names[index]);
		if (original && replacement) MSHookFunction(original, replacement, NULL);
		else TsumugiReport(@"%s not switched", names[index]);
	}
}

// Safari's own code still takes memory from iOS's library. Before iOS 16 a process may only have room for one protected area, and ours has it, so iOS's library is started without one.
static void TsumugiStartSystemMemory(void *system) {
	void *(*allocate)(size_t size) = dlsym(system, "_ZN3WTF10fastMallocEm");
	void (*release)(void *memory) = dlsym(system, "_ZN3WTF8fastFreeEPv");
	if (!allocate || !release) return;

	setenv("GIGACAGE_ENABLED", "0", 1);
	release(allocate(16));
	unsetenv("GIGACAGE_ENABLED");
}

static void *TsumugiOpenOwn(NSString *name) {
	return dlopen([@(TsumugiLibraryFolder()) stringByAppendingPathComponent:name].fileSystemRepresentation, RTLD_NOW);
}

// Safari's own code calls these inside the shared cache, where there is no pointer to change.
void TsumugiSwitchFunctions(void) {
	static const char *const webKit[] = {
		"WKArrayGetItemAtIndex", "WKArrayGetSize", "WKBundleFrameCreateFrameHandle", "WKBundleHitTestResultCopyAbsoluteLinkURL",
		"WKBundleHitTestResultGetFrame", "WKBundleHitTestResultGetTargetFrame", "WKBundlePageIsUsingEphemeralSession",
		"WKBundlePageSetUIClient", "WKDictionarySetItem", "WKMutableDictionaryCreate", "WKStringCopyCFString", "WKStringCreateWithUTF8CString",
	};

	// JSValueMakeNull and JSValueMakeUndefined are missing on purpose: they return the same constants in both versions.
	static const char *const javaScriptCore[] = {
		"JSClassCreate", "JSContextGetGlobalContext", "JSContextGetGlobalObject", "JSEvaluateScript", "JSGlobalContextCreateInGroup",
		"JSGlobalContextRelease", "JSGlobalContextRetain", "JSObjectCallAsFunction", "JSObjectCopyPropertyNames", "JSObjectDeleteProperty",
		"JSObjectGetPrivate", "JSObjectGetProperty", "JSObjectGetPropertyAtIndex", "JSObjectGetTypedArrayByteLength", "JSObjectGetTypedArrayBytesPtr",
		"JSObjectHasProperty", "JSObjectIsFunction", "JSObjectMake", "JSObjectMakeArray", "JSObjectMakeDeferredPromise", "JSObjectMakeError",
		"JSObjectMakeFunctionWithCallback", "JSObjectSetPrivate", "JSObjectSetProperty", "JSPropertyNameAccumulatorAddName",
		"JSPropertyNameArrayGetNameAtIndex", "JSPropertyNameArrayRelease", "JSScriptCreateReferencingImmortalASCIIText", "JSScriptEvaluate",
		"JSStringCopyCFString", "JSStringCreateWithCFString", "JSStringCreateWithCharacters", "JSStringCreateWithUTF8CString",
		"JSStringGetLength", "JSStringIsEqualToUTF8CString", "JSValueCreateJSONString", "JSValueGetTypedArrayType", "JSValueIsArray",
		"JSValueIsBoolean", "JSValueIsNull", "JSValueIsObject", "JSValueIsObjectOfClass", "JSValueIsString",
		"JSValueMakeBoolean", "JSValueMakeFromJSONString", "JSValueMakeNumber", "JSValueMakeString", "JSValueProtect", "JSValueToBoolean",
		"JSValueToNumber", "JSValueToObject", "JSValueToStringCopy", "JSValueUnprotect", "JSWeakObjectMapCreate", "JSWeakObjectMapGet",
		"JSWeakObjectMapRemove", "JSWeakObjectMapSet",
	};

	void *system = dlopen(TSUMUGI_WEBKIT.UTF8String, RTLD_NOW);
	void *current = TsumugiOpenOwn(@"TsumugiWebKit.dylib");
	if (system && current) {
		if (@available(iOS 16, *)) {
			TsumugiSwitchNamedFunctions(system, current, webKit, sizeof webKit / sizeof *webKit);
			TsumugiSwitchShortFunction(system, current, "WKBundleIsProcessingUserGesture", "WKBundleSetDatabaseQuota");
			TsumugiSwitchTypes(system, current);
		} else {
			static const char *const session[] = {"WKBundlePageIsUsingEphemeralSession"};
			TsumugiSwitchNamedFunctions(system, current, session, 1);

			// Safari's extensions ask this from iOS 15 on.
			if (@available(iOS 15, *)) TsumugiSwitchShortFunction(system, current, "WKBundleIsProcessingUserGesture", "WKBundleSetDatabaseQuota");
		}
	}

	system = dlopen(TSUMUGI_JAVASCRIPTCORE.UTF8String, RTLD_NOW);
	current = TsumugiOpenOwn(@"TsumugiJavaScriptCore.dylib");
	if (system && current) {
		if (!@available(iOS 16, *)) TsumugiStartSystemMemory(system);

		TsumugiSwitchNamedFunctions(system, current, javaScriptCore, sizeof javaScriptCore / sizeof *javaScriptCore);

		// These are shorter than a hook on at least one iOS version. scripts/converter/hook_lengths.py lists the lengths.
		TsumugiSwitchShortFunction(system, current, "JSContextGetGroup", "JSObjectMakeDate");
		TsumugiSwitchShortFunction(system, current, "JSPropertyNameArrayGetCount", "JSObjectMakeRegExp");
		TsumugiSwitchShortFunction(system, current, "JSStringGetCharactersPtr", "JSValueIsEqual");
		TsumugiSwitchShortFunction(system, current, "JSStringRelease", "JSValueIsStrictEqual");
		TsumugiSwitchShortFunction(system, current, "JSStringRetain", "JSObjectMakeConstructor");
		TsumugiSwitchShortFunction(system, current, "JSValueIsNumber", "JSValueIsInstanceOfConstructor");
		TsumugiSwitchShortFunction(system, current, "JSValueIsUndefined", "JSObjectCallAsConstructor");
	}

	TsumugiReport(@"functions switched");
}
