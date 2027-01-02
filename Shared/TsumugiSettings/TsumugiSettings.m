#import "TsumugiSettings.h"

static const NSUInteger TsumugiLongestIdentityText = 1024;
static const NSUInteger TsumugiLongestWebsite = 253;
static const NSUInteger TsumugiLongestLabel = 63;

static BOOL TsumugiHasOnly(NSString *text, NSString *characters) {
	return [text rangeOfCharacterFromSet:[NSCharacterSet characterSetWithCharactersInString:characters].invertedSet].location == NSNotFound;
}

static BOOL TsumugiIsAddress(NSArray<NSString *> *parts) {
	if (parts.count != 4) return NO;

	for (NSString *part in parts)
		if (!TsumugiHasOnly(part, @"0123456789") || ![part isEqualToString:@(part.integerValue).stringValue] || part.integerValue > 255) return NO;

	return YES;
}

BOOL TsumugiIsWebsite(NSString *name) {
	if (![name isKindOfClass:NSString.class] || name.length > TsumugiLongestWebsite) return NO;
	if ([name isEqualToString:@"localhost"]) return YES;

	NSArray<NSString *> *labels = [name componentsSeparatedByString:@"."];
	if (labels.count < 2) return NO;

	for (NSString *label in labels)
		if (!label.length || label.length > TsumugiLongestLabel || !TsumugiHasOnly(label, @"abcdefghijklmnopqrstuvwxyz0123456789-_")) return NO;

	// Browsers read a name that ends in a number as an address, and that has nothing below it.
	if (TsumugiHasOnly(labels.lastObject, @"0123456789")) return TsumugiIsAddress(labels);

	return !_CFHostIsDomainTopLevel((__bridge CFStringRef)name);
}

BOOL TsumugiIsIdentityText(NSString *text) {
	if (![text isKindOfClass:NSString.class] || text.length > TsumugiLongestIdentityText) return NO;

	for (NSUInteger index = 0; index < text.length; index++) {
		unichar character = [text characterAtIndex:index];
		if (character < ' ' || character > '~') return NO;
	}

	return YES;
}

NSArray<NSString *> *TsumugiUserAgentKeys(void) {
	return @[TSUMUGI_SETTING_DEVICE, TSUMUGI_SETTING_ENGINE, TSUMUGI_SETTING_BROWSER];
}

NSArray<NSString *> *TsumugiIdentityKeys(void) {
	return [TsumugiUserAgentKeys() arrayByAddingObjectsFromArray:@[TSUMUGI_SETTING_PLATFORM, TSUMUGI_SETTING_VENDOR]];
}

// What the main page and a rule both can have.
static NSMutableDictionary<NSString *, id> *TsumugiCleanValues(NSDictionary<NSString *, id> *settings, NSArray<NSString *> *ownSwitches, NSArray<NSString *> *compilers) {
	NSMutableDictionary<NSString *, id> *clean = [NSMutableDictionary dictionary];
	NSNumber *calls = settings[TSUMUGI_SETTING_CALLS];
	if ([calls isKindOfClass:NSNumber.class]) clean[TSUMUGI_SETTING_VOICE_CALLS] = clean[TSUMUGI_SETTING_VIDEO_CALLS] = @(calls.boolValue);

	NSArray<NSString *> *sharedSwitches = @[TSUMUGI_SETTING_WEBASSEMBLY, TSUMUGI_SETTING_WEBGL, TSUMUGI_SETTING_VOICE_CALLS, TSUMUGI_SETTING_VIDEO_CALLS];
	for (NSString *key in [sharedSwitches arrayByAddingObjectsFromArray:ownSwitches])
		if ([settings[key] isKindOfClass:NSNumber.class]) clean[key] = @([settings[key] boolValue]);

	id compiler = settings[TSUMUGI_SETTING_COMPILER];
	if (compiler && [compilers containsObject:compiler]) clean[TSUMUGI_SETTING_COMPILER] = compiler;

	for (NSString *key in TsumugiIdentityKeys())
		if (TsumugiIsIdentityText(settings[key])) clean[key] = settings[key];

	return clean;
}

NSDictionary<NSString *, id> *TsumugiCleanSettings(NSDictionary<NSString *, id> *settings) {
	if (![settings isKindOfClass:NSDictionary.class]) return @{};

	NSMutableDictionary<NSString *, id> *clean = TsumugiCleanValues(settings, @[TSUMUGI_SETTING_ENABLED, TSUMUGI_SETTING_SYSTEM_COMPILER], @[TSUMUGI_COMPILER_BASIC, TSUMUGI_COMPILER_FULL]);
	for (NSString *key in TsumugiIdentityKeys())
		if (![clean[key] length]) clean[key] = nil;

	NSDictionary<NSString *, NSDictionary *> *rules = settings[TSUMUGI_SETTING_RULES];
	if (![rules isKindOfClass:NSDictionary.class]) return clean;

	NSMutableDictionary<NSString *, NSDictionary *> *cleanRules = [NSMutableDictionary dictionary];
	for (NSString *website in rules)
		if (TsumugiIsWebsite(website) && [rules[website] isKindOfClass:NSDictionary.class]) cleanRules[website] = TsumugiCleanValues(rules[website], @[TSUMUGI_SETTING_SUBDOMAINS], @[TSUMUGI_COMPILER_OFF, TSUMUGI_COMPILER_BASIC, TSUMUGI_COMPILER_FULL]);
	if (cleanRules.count) clean[TSUMUGI_SETTING_RULES] = cleanRules;

	return clean;
}

NSDictionary<NSString *, id> *TsumugiReadSettings(NSString *folder) {
	NSString *path = [folder stringByAppendingPathComponent:TSUMUGI_SETTINGS_FILE];
	struct stat info;
	if (lstat(path.fileSystemRepresentation, &info) || !S_ISREG(info.st_mode) || info.st_uid || info.st_mode & (S_IWGRP | S_IWOTH)) return @{};

	NSData *data = [NSData dataWithContentsOfFile:path];
	NSDictionary *settings = data ? [NSPropertyListSerialization propertyListWithData:data options:NSPropertyListImmutable format:NULL error:NULL] : nil;
	return TsumugiCleanSettings(settings);
}

BOOL TsumugiSettingIsOn(NSDictionary<NSString *, id> *settings, NSString *key) {
	NSNumber *value = settings[key];
	return value ? value.boolValue : ![@[TSUMUGI_SETTING_WEBASSEMBLY, TSUMUGI_SETTING_SYSTEM_COMPILER, TSUMUGI_SETTING_SUBDOMAINS] containsObject:key];
}

NSString *TsumugiSettingText(NSDictionary<NSString *, id> *settings, NSString *key) {
	return settings[key];
}
