#import "TsumugiKind.h"

// Nobody could unlock, set up, repair, call or pay with a device when one of these fails, so a fault here must never reach them. Keep this list when adding others.
static BOOL TsumugiIsEssential(NSString *identifier) {
	NSArray<NSArray<NSString *> *> *groups = @[
		// Home Screen, Lock Screen, keyboard and accessibility
		@[@"springboard", @"AXRemoteViewService", @"AXUIViewService", @"ClockAngel", @"HearingApp", @"InputUI", @"PaperBoard", @"PosterBoard", @"PreBoard", @"SleepLockScreen", @"Spotlight", @"siri"],
		// Passcode, Face ID and accounts
		@[@"AAUIViewService", @"AccountAuthenticationDialog", @"AuthKitUIService", @"CompanionAuthViewService", @"CoreAuthUI", @"FCAuthenticationUI", @"LoginUI", @"ScreenTimeUnlock", @"TrustMe", @"ctkui"],
		// Setup, updates, repair and Settings
		@[@"CBRemoteSetup", @"CarPlaySettings", @"CheckerBoard", @"Diagnostics", @"DiagnosticsReporter", @"DiagnosticsService", @"MBHelperApp", @"Preferences", @"RecoverDeviceUI", @"SharingViewService", @"purplebuddy", @"susuiservice"],
		// Calls and cellular
		@[@"CTCarrierSpaceAuth", @"CTNotifyUIService", @"DataActivation", @"InCallService", @"SIMSetupUIService", @"SOSBuddy", @"facetime", @"mobilephone"],
		// Wallet and payments
		@[@"ContactlessUIService", @"Passbook", @"PassbookBanner", @"PassbookSecureUIService", @"PassbookStub", @"PassbookUISceneService", @"PassbookUIService", @"ProximityReaderUIService", @"RemotePassUIService", @"SubcredentialUIService"],
	];

	for (NSArray<NSString *> *group in groups)
		for (NSString *name in group)
			if ([identifier caseInsensitiveCompare:[@"com.apple." stringByAppendingString:name]] == NSOrderedSame) return YES;

	return NO;
}

// Apple's apps that only show websites: Safari, the Safari page that apps open, and the sign-in page of a Wi-Fi network. iOS also uses the Safari page for websites on the Home Screen.
static BOOL TsumugiIsBrowser(NSString *identifier) {
	return [@[@"com.apple.mobilesafari", @"com.apple.SafariViewService", @"com.apple.WebSheet"] containsObject:identifier];
}

// Installed apps sit in a folder named by a UUID, and so do the Apple apps that can be deleted. The jailbreak's own apps, its package manager included, sit elsewhere, so a fault here can't get in the way of removing the tweak.
static BOOL TsumugiIsInstalledApp(NSString *bundle) {
	NSString *folder = bundle.stringByDeletingLastPathComponent;
	if (![bundle.pathExtension isEqualToString:@"app"] || ![folder.stringByDeletingLastPathComponent hasSuffix:@"/containers/Bundle/Application"]) return NO;

	return [[NSUUID alloc] initWithUUIDString:folder.lastPathComponent] != nil;
}

// On rootful jailbreaks the package manager is in the same folder. iOS's background programs are elsewhere.
static BOOL TsumugiIsSystemApp(NSString *identifier, NSString *bundle) {
	return [identifier hasPrefix:@"com.apple."] && [bundle.pathExtension isEqualToString:@"app"] && [bundle.stringByDeletingLastPathComponent isEqualToString:@"/Applications"];
}

static BOOL TsumugiIsExtension(NSString *identifier, NSString *bundle) {
	if (![bundle.pathExtension isEqualToString:@"appex"]) return NO;

	NSString *app = bundle.stringByDeletingLastPathComponent.stringByDeletingLastPathComponent;
	if (TsumugiIsEssential([NSBundle bundleWithPath:app].bundleIdentifier ?: @"")) return NO;

	return [identifier hasPrefix:@"com.apple."] || TsumugiIsInstalledApp(app);
}

TsumugiKind TsumugiFindKind(NSString *identifier, NSString *bundle) {
	if (!identifier || !bundle || TsumugiIsEssential(identifier)) return TsumugiKindNone;
	if (TsumugiIsBrowser(identifier)) return TsumugiKindBrowser;
	if (TsumugiIsInstalledApp(bundle)) return TsumugiKindInstalledApp;
	if (TsumugiIsSystemApp(identifier, bundle)) return TsumugiKindSystemApp;
	if (TsumugiIsExtension(identifier, bundle)) return TsumugiKindExtension;

	return TsumugiKindNone;
}
