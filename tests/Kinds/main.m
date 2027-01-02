#import "main.h"

static int failures;

static void TsumugiCheck(TsumugiKind expected, NSString *identifier, NSString *bundle) {
	TsumugiKind kind = TsumugiFindKind(identifier, bundle);
	if (kind == expected) return;

	failures++;
	printf("FAIL %s in %s is %lu, not %lu\n", identifier.UTF8String, bundle.UTF8String, (unsigned long)kind, (unsigned long)expected);
}

static NSString *TsumugiInstalled(NSString *name) {
	return [NSString stringWithFormat:@"/private/var/containers/Bundle/Application/2F1C7E5A-6B0D-4B57-9C0E-6D1B7F0C9A11/%@", name];
}

// Writes an app with an extension, because the kind of an extension depends on the app around it.
static NSString *TsumugiMakeExtension(NSString *identifier) {
	NSString *app = [NSTemporaryDirectory() stringByAppendingPathComponent:[NSString stringWithFormat:@"%@/Test.app", NSUUID.UUID.UUIDString]];
	NSString *extension = [app stringByAppendingPathComponent:@"PlugIns/Test.appex"];
	[NSFileManager.defaultManager createDirectoryAtPath:extension withIntermediateDirectories:YES attributes:nil error:nil];
	[@{@"CFBundleIdentifier": identifier} writeToFile:[app stringByAppendingPathComponent:@"Info.plist"] atomically:YES];

	return extension;
}

int main(void) {
	@autoreleasepool {
		NSArray<NSString *> *essential = @[
			@"springboard", @"PreBoard", @"PosterBoard", @"InputUI", @"Spotlight", @"siri",
			@"CoreAuthUI", @"LoginUI", @"TrustMe", @"ctkui", @"AuthKitUIService",
			@"Preferences", @"purplebuddy", @"susuiservice", @"CheckerBoard", @"RecoverDeviceUI", @"MBHelperApp", @"SharingViewService", @"Diagnostics",
			@"mobilephone", @"InCallService", @"SOSBuddy", @"facetime", @"SIMSetupUIService", @"DataActivation",
			@"Passbook", @"PassbookUIService", @"ContactlessUIService", @"AXUIViewService", @"HearingApp"
		];
		for (NSString *name in essential) {
			NSString *identifier = [@"com.apple." stringByAppendingString:name];
			NSString *extension = TsumugiMakeExtension(identifier);

			TsumugiCheck(TsumugiKindNone, identifier, @"/Applications/Test.app");
			TsumugiCheck(TsumugiKindNone, identifier, TsumugiInstalled(@"Test.app"));
			TsumugiCheck(TsumugiKindNone, identifier.lowercaseString, @"/Applications/Test.app");
			TsumugiCheck(TsumugiKindNone, [identifier stringByAppendingString:@".extension"], extension);

			[NSFileManager.defaultManager removeItemAtPath:extension.stringByDeletingLastPathComponent.stringByDeletingLastPathComponent.stringByDeletingLastPathComponent error:nil];
		}

		NSDictionary<NSString *, NSString *> *others = @{
			@"org.coolstar.SileoStore": @"/Applications/Sileo.app",
			@"com.saurik.Cydia": @"/Applications/Cydia.app",
			@"xyz.willy.Zebra": @"/var/jb/Applications/Zebra.app",
			@"com.tigisoftware.Filza": @"/private/var/containers/Bundle/Application/.jbroot-0123456789ABCDEF/Applications/Filza.app",
			@"com.apple.carplay": @"/System/Library/CoreServices/CarPlay.app",
			@"com.apple.VoiceOverTouch": @"/System/Library/CoreServices/VoiceOverTouch.app",
			@"com.apple.imagent": @"/System/Library/PrivateFrameworks/IMCore.framework/imagent.app",
			@"com.apple.test": @"/Applications/Test.app/Inner.app",
			@"com.apple.plain": @"/usr/libexec",
			@"com.example.inside": TsumugiInstalled(@"Example.app/Inner.app"),
		};
		for (NSString *identifier in others) TsumugiCheck(TsumugiKindNone, identifier, others[identifier]);
		TsumugiCheck(TsumugiKindNone, nil, @"/Applications/Test.app");
		TsumugiCheck(TsumugiKindNone, @"com.apple.test", nil);

		TsumugiCheck(TsumugiKindBrowser, @"com.apple.mobilesafari", @"/Applications/MobileSafari.app");
		TsumugiCheck(TsumugiKindBrowser, @"com.apple.SafariViewService", @"/Applications/SafariViewService.app");
		TsumugiCheck(TsumugiKindBrowser, @"com.apple.WebSheet", @"/Applications/WebSheet.app");

		for (NSString *name in @[@"AppStore", @"MobileSMS", @"camera", @"mobileslideshow", @"mobilesms.compose", @"ios.StoreKitUIService"])
			TsumugiCheck(TsumugiKindSystemApp, [@"com.apple." stringByAppendingString:name], @"/Applications/Test.app");

		TsumugiCheck(TsumugiKindInstalledApp, @"com.example.app", TsumugiInstalled(@"Example.app"));
		TsumugiCheck(TsumugiKindInstalledApp, @"com.apple.mobilemail", TsumugiInstalled(@"MobileMail.app"));

		TsumugiCheck(TsumugiKindExtension, @"com.example.app.share", TsumugiInstalled(@"Example.app/PlugIns/Share.appex"));
		TsumugiCheck(TsumugiKindExtension, @"com.apple.mobilesafari.share", @"/Applications/MobileSafari.app/PlugIns/Share.appex");
		TsumugiCheck(TsumugiKindNone, @"org.coolstar.SileoStore.share", @"/Applications/Sileo.app/PlugIns/Share.appex");
	}

	printf(failures ? "%d failed\n" : "all kinds are right\n", failures);
	return failures != 0;
}
