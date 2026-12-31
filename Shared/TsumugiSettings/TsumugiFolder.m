#import "TsumugiFolder.h"

BOOL TsumugiIsNeeded(void) {
	NSOperatingSystemVersion own = {17, 7, 0};
	return ![NSProcessInfo.processInfo isOperatingSystemAtLeastVersion:own];
}

BOOL TsumugiIsEnabled(void) {
	return TsumugiSettingIsOn(TsumugiReadSettings(TsumugiSettingsFolder()), TSUMUGI_SETTING_ENABLED);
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

// The installer writes the file, and its first word tells the two apart.
static TsumugiProblem TsumugiFindInstallProblem(void) {
	NSString *file = [TsumugiSettingsFolder() stringByAppendingPathComponent:@"Blocked"];
	if (access(file.fileSystemRepresentation, F_OK)) return TsumugiProblemNone;

	NSString *text = [NSString stringWithContentsOfFile:file encoding:NSUTF8StringEncoding error:nil];
	return [text hasPrefix:@"untested"] ? TsumugiProblemUntested : TsumugiProblemBlocked;
}

TsumugiProblem TsumugiFindProblem(void) {
	if (!TsumugiIsNeeded()) return TsumugiProblemNone;

	if (@available(iOS 17, *)) {
		TsumugiProblem problem = TsumugiFindInstallProblem();
		if (problem) return problem;
	}

	return TsumugiHasLibraries() ? TsumugiProblemNone : TsumugiProblemMissing;
}
