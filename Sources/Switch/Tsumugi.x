#import "Tsumugi.h"

// Apple's first web view would normally do this. Other libraries still make strings with Apple's copy, and freeing one off the main thread needs its main run loop.
static void TsumugiPrepareSystemMainThread(void) {
	if (!NSThread.isMainThread) {
		dispatch_async(dispatch_get_main_queue(), ^{
			TsumugiPrepareSystemMainThread();
		});
		return;
	}

	void *system = dlopen(TSUMUGI_JAVASCRIPTCORE.fileSystemRepresentation, RTLD_LAZY | RTLD_NOLOAD);
	void (*initializeMainThread)(void) = (void (*)(void))dlsym(system, "_ZN3WTF20initializeMainThreadEv");

	if (system && initializeMainThread) initializeMainThread();
}

static BOOL TsumugiIsSafari(void) {
	return [@[@"com.apple.mobilesafari", @"com.apple.SafariViewService"] containsObject:NSBundle.mainBundle.bundleIdentifier];
}

// Installed apps sit in a folder named by a UUID. The jailbreak's own apps, its package manager included, keep iOS's WebKit so a fault here can't get in the way of removing the tweak.
static BOOL TsumugiIsInstalledApp(void) {
	NSString *bundle = NSBundle.mainBundle.bundlePath;
	NSString *folder = bundle.stringByDeletingLastPathComponent;
	if (![bundle.pathExtension isEqualToString:@"app"] || ![folder.stringByDeletingLastPathComponent hasSuffix:@"/containers/Bundle/Application"]) return NO;

	return [[NSUUID alloc] initWithUUIDString:folder.lastPathComponent] != nil;
}

static BOOL TsumugiIsWanted(void) {
	NSDictionary<NSString *, id> *settings = TsumugiReadSettings(TsumugiSettingsFolder());
	if (!TsumugiSettingIsOn(settings, TSUMUGI_SETTING_ENABLED, YES)) return NO;

	return ![settings[TSUMUGI_SETTING_DISABLED_APPS] containsObject:NSBundle.mainBundle.bundleIdentifier ?: @""];
}

%ctor {
	@autoreleasepool {
		BOOL safari = TsumugiIsSafari();
		if (!safari && !TsumugiIsInstalledApp()) return;
		if (!TsumugiIsNeeded() || TsumugiIsBlocked() || !TsumugiIsWanted() || !TsumugiHasLibraries()) return;

		TsumugiReportPrepare();
		TsumugiReport(@"start");

		// Modoru looks for this and leaves out its own stand-ins for newer WebKit methods.
		setenv("TSUMUGI_WEBKIT", "17.7", 1);

		TsumugiSupportNewBlocks();

		if (safari) {
			BOOL switched = TsumugiSwitchStart(TsumugiLibraryFolder(), @[TSUMUGI_WEBKIT], nil);
			if (switched) {
				TsumugiPrepareSystemMainThread();
				TsumugiShowFullScreenVideo();
			}
		} else {
			TsumugiSwitchOnFirstUse(TsumugiLibraryFolder(), TSUMUGI_WEBKIT, ^{
				TsumugiPrepareSystemMainThread();
				TsumugiShowFullScreenVideo();
			});
		}

		TsumugiReport(@"ready");
	}
}
