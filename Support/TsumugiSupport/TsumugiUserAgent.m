#import "TsumugiUserAgent.h"

CFDictionaryRef TsumugiCopySystemVersion(void) {
	CFDictionaryRef system = _CFCopySystemVersionDictionary();
	if (!system) return NULL;

	NSMutableDictionary *changed = [(__bridge_transfer NSDictionary *)system mutableCopy];
	changed[(__bridge NSString *)_kCFSystemVersionProductVersionKey] = TSUMUGI_REPORTED_SYSTEM;
	return CFBridgingRetain(changed);
}

// Safari and some apps add "Version/16.3" themselves.
static NSString *TsumugiChangedName(NSString *name) {
	return [name stringByReplacingOccurrencesOfString:@"Version/[0-9.]+" withString:@"Version/" TSUMUGI_REPORTED_SAFARI options:NSRegularExpressionSearch range:NSMakeRange(0, name.length)];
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

void TsumugiPrepareUserAgent(void) {
	static BOOL done;
	Class view = done ? Nil : TsumugiOwnClass("WKWebView");
	Class configuration = done ? Nil : TsumugiOwnClass("WKWebViewConfiguration");
	if (!view || !configuration) return;

	done = YES;
	TsumugiChangeName(configuration, @"applicationNameForUserAgent");
	TsumugiChangeName(configuration, @"_applicationNameForDesktopUserAgent");
	TsumugiChangeNameSetter(configuration, @"setApplicationNameForUserAgent:");
	TsumugiChangeNameSetter(configuration, @"_setApplicationNameForDesktopUserAgent:");
	TsumugiChangeNameSetter(view, @"_setApplicationNameForUserAgent:");

	// Safari on an iPad gives each page its text here.
	Class page = TsumugiOwnClass("WKWebpagePreferences");
	TsumugiChangeNameSetter(page, @"_setApplicationNameForUserAgentWithModernCompatibility:");
	if ([NSBundle.mainBundle.bundleIdentifier isEqualToString:@"com.apple.mobilesafari"]) TsumugiChangeNameSetter(page, @"_setCustomUserAgent:");
}
