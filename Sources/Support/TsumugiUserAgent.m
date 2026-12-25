#import "TsumugiUserAgent.h"

static NSString *TsumugiReportedVersion(void) {
	return TsumugiSettingText(TsumugiCurrentSettings(), TSUMUGI_SETTING_VERSION);
}

CFDictionaryRef TsumugiCopySystemVersion(void) {
	CFDictionaryRef system = _CFCopySystemVersionDictionary();
	NSString *version = TsumugiReportedVersion();
	if (!system || !version) return system;

	NSMutableDictionary *changed = [(__bridge_transfer NSDictionary *)system mutableCopy];
	changed[(__bridge NSString *)_kCFSystemVersionProductVersionKey] = version;
	return CFBridgingRetain(changed);
}

// Safari and some apps add "Version/16.3" themselves.
static NSString *TsumugiChangedName(NSString *name) {
	NSString *version = TsumugiReportedVersion();
	if (!version || !name) return name;

	return [name stringByReplacingOccurrencesOfString:@"Version/[0-9.]+" withString:[@"Version/" stringByAppendingString:version] options:NSRegularExpressionSearch range:NSMakeRange(0, name.length)];
}

static void TsumugiChangeName(Class class, NSString *selectorName) {
	SEL selector = NSSelectorFromString(selectorName);
	Method method = class_getInstanceMethod(class, selector);
	if (!method) return;

	NSString *(*original)(id, SEL) = (NSString * (*)(id, SEL)) method_getImplementation(method);
	method_setImplementation(method, imp_implementationWithBlock(^NSString *(id object) {
		return TsumugiChangedName(original(object, selector));
	}));
}

static void TsumugiChangeNameSetter(Class class, NSString *selectorName) {
	SEL selector = NSSelectorFromString(selectorName);
	Method method = class_getInstanceMethod(class, selector);
	if (!method) return;

	void (*original)(id, SEL, NSString *) = (void (*)(id, SEL, NSString *))method_getImplementation(method);
	method_setImplementation(method, imp_implementationWithBlock(^(id object, NSString *name) {
		original(object, selector, TsumugiChangedName(name));
	}));
}

// An app that sets a user agent of its own keeps it.
static void TsumugiUseUserAgent(Class class, NSString *userAgent) {
	Method setter = class_getInstanceMethod(class, @selector(setCustomUserAgent:));
	Method start = class_getInstanceMethod(class, NSSelectorFromString(@"_initializeWithConfiguration:"));
	if (!setter || !start) return;

	void (*setUserAgent)(id, SEL, NSString *) = (void (*)(id, SEL, NSString *))method_getImplementation(setter);
	method_setImplementation(setter, imp_implementationWithBlock(^(id view, NSString *own) {
		setUserAgent(view, @selector(setCustomUserAgent:), own.length ? own : userAgent);
	}));

	void (*initialize)(id, SEL, id) = (void (*)(id, SEL, id))method_getImplementation(start);
	method_setImplementation(start, imp_implementationWithBlock(^(id<TsumugiWebView> view, id configuration) {
		initialize(view, NSSelectorFromString(@"_initializeWithConfiguration:"), configuration);
		if (![view customUserAgent].length) [view setCustomUserAgent:userAgent];
	}));
}

void TsumugiPrepareUserAgent(void) {
	static BOOL done;
	Class view = done ? Nil : TsumugiOwnClass("WKWebView");
	Class configuration = done ? Nil : TsumugiOwnClass("WKWebViewConfiguration");
	if (!view || !configuration) return;

	done = YES;
	NSString *userAgent = TsumugiSettingText(TsumugiCurrentSettings(), TSUMUGI_SETTING_USER_AGENT);
	if (userAgent) TsumugiUseUserAgent(view, userAgent);
	if (!TsumugiReportedVersion()) return;

	TsumugiChangeName(configuration, @"applicationNameForUserAgent");
	TsumugiChangeName(configuration, @"_applicationNameForDesktopUserAgent");
	TsumugiChangeNameSetter(configuration, @"setApplicationNameForUserAgent:");
	TsumugiChangeNameSetter(configuration, @"_setApplicationNameForDesktopUserAgent:");
	TsumugiChangeNameSetter(view, @"_setApplicationNameForUserAgent:");

	// Safari on an iPad gives each page its text here.
	Class page = TsumugiOwnClass("WKWebpagePreferences");
	TsumugiChangeNameSetter(page, @"_setApplicationNameForUserAgentWithModernCompatibility:");
	TsumugiChangeNameSetter(page, @"_setCustomUserAgent:");
}
