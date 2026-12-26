#import "TsumugiSettings.h"

static NSArray<NSString *> *TsumugiSwitches(void) {
	return @[TSUMUGI_SETTING_WEBASSEMBLY, TSUMUGI_SETTING_WEBGL, TSUMUGI_SETTING_CALLS];
}

NSDictionary<NSString *, id> *TsumugiCleanSettings(NSDictionary<NSString *, id> *settings) {
	NSMutableDictionary<NSString *, id> *clean = [NSMutableDictionary dictionary];
	if (![settings isKindOfClass:NSDictionary.class]) return clean;

	for (NSString *key in TsumugiSwitches())
		if ([settings[key] isKindOfClass:NSNumber.class]) clean[key] = @([settings[key] boolValue]);

	NSString *compiler = settings[TSUMUGI_SETTING_COMPILER];
	if ([compiler isEqual:TSUMUGI_COMPILER_BASIC] || [compiler isEqual:TSUMUGI_COMPILER_FULL]) clean[TSUMUGI_SETTING_COMPILER] = compiler;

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
