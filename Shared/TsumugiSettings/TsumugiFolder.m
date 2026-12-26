#import "TsumugiFolder.h"

BOOL TsumugiIsNeeded(void) {
	NSOperatingSystemVersion own = {17, 7, 0};
	return ![NSProcessInfo.processInfo isOperatingSystemAtLeastVersion:own];
}

BOOL TsumugiIsBlocked(void) {
	if (@available(iOS 17, *)) return !access([TsumugiSettingsFolder() stringByAppendingPathComponent:@"Blocked"].fileSystemRepresentation, F_OK);
	return NO;
}

NSString *TsumugiSettingsFolder(void) {
	return jbroot(@TSUMUGI_FOLDER);
}

const char *TsumugiLibraryFolder(void) {
	static const char *folder;
	static dispatch_once_t once;
	dispatch_once(&once, ^{
		NSString *set = @"14";
		if (@available(iOS 16, *)) set = @"16";
		folder = strdup([TsumugiSettingsFolder() stringByAppendingPathComponent:set].fileSystemRepresentation);
	});

	return folder;
}

BOOL TsumugiHasLibraries(void) {
	return !access([@(TsumugiLibraryFolder()) stringByAppendingPathComponent:@"TsumugiWebKit.dylib"].fileSystemRepresentation, F_OK);
}
