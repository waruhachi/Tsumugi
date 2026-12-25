#import "TsumugiSettings.h"

enum {
	TsumugiLongestText = 512,
	TsumugiMostApps = 4096,
};

static NSArray<NSString *> *TsumugiSwitches(void) {
	return @[TSUMUGI_SETTING_ENABLED, TSUMUGI_SETTING_WEBASSEMBLY, TSUMUGI_SETTING_WEBGL, TSUMUGI_SETTING_CALLS];
}

static BOOL TsumugiIsPlainText(id value) {
	if (![value isKindOfClass:NSString.class] || ![value length] || [value length] > TsumugiLongestText) return NO;

	// Printable ASCII only. A line break here would let the text add headers to every request.
	NSCharacterSet *others = [NSCharacterSet characterSetWithRange:NSMakeRange(' ', '~' - ' ' + 1)].invertedSet;
	return [value rangeOfCharacterFromSet:others].location == NSNotFound;
}

BOOL TsumugiIsVersion(NSString *text) {
	if (!TsumugiIsPlainText(text)) return NO;

	return [text rangeOfString:@"^[0-9]{1,3}(\\.[0-9]{1,3}){0,2}$" options:NSRegularExpressionSearch].location != NSNotFound;
}

NSDictionary<NSString *, id> *TsumugiCleanSettings(NSDictionary<NSString *, id> *settings) {
	NSMutableDictionary<NSString *, id> *clean = [NSMutableDictionary dictionary];
	if (![settings isKindOfClass:NSDictionary.class]) return clean;

	for (NSString *key in TsumugiSwitches())
		if ([settings[key] isKindOfClass:NSNumber.class]) clean[key] = @([settings[key] boolValue]);

	NSString *compiler = settings[TSUMUGI_SETTING_COMPILER];
	if ([compiler isEqual:TSUMUGI_COMPILER_BASIC] || [compiler isEqual:TSUMUGI_COMPILER_FULL]) clean[TSUMUGI_SETTING_COMPILER] = compiler;

	if (TsumugiIsVersion(settings[TSUMUGI_SETTING_VERSION])) clean[TSUMUGI_SETTING_VERSION] = settings[TSUMUGI_SETTING_VERSION];
	if (TsumugiIsPlainText(settings[TSUMUGI_SETTING_USER_AGENT])) clean[TSUMUGI_SETTING_USER_AGENT] = settings[TSUMUGI_SETTING_USER_AGENT];

	NSArray *apps = settings[TSUMUGI_SETTING_DISABLED_APPS];
	if ([apps isKindOfClass:NSArray.class] && apps.count <= TsumugiMostApps) {
		NSPredicate *plain = [NSPredicate predicateWithBlock:^BOOL(id app, NSDictionary *bindings) {
			return TsumugiIsPlainText(app);
		}];
		clean[TSUMUGI_SETTING_DISABLED_APPS] = [apps filteredArrayUsingPredicate:plain];
	}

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

BOOL TsumugiSettingIsOn(NSDictionary<NSString *, id> *settings, NSString *key, BOOL standard) {
	NSNumber *value = settings[key];
	return value ? value.boolValue : standard;
}

NSString *TsumugiSettingText(NSDictionary<NSString *, id> *settings, NSString *key) {
	return settings[key];
}
