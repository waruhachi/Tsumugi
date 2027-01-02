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

static void TsumugiFinishSwitch(void) {
	TsumugiPrepareSystemMainThread();
	TsumugiSwitchPreferenceFunctions();
	TsumugiShowFullScreenVideo();
}

static BOOL TsumugiIsSafari(void) {
	return [NSBundle.mainBundle.bundleIdentifier isEqualToString:@"com.apple.mobilesafari"];
}

// A website on the Home Screen is an app of its own that shows the Safari page.
static BOOL TsumugiShowsHomeScreenWebsite(void) {
	NSArray<NSString *> *programs = @[@"com.apple.webapp", @"com.apple.SafariViewService"];
	return [programs containsObject:NSBundle.mainBundle.bundleIdentifier ?: @""];
}

%ctor {
	@autoreleasepool {
		TsumugiKind kind = TsumugiFindKind(NSBundle.mainBundle.bundleIdentifier, NSBundle.mainBundle.bundlePath);
		if (kind == TsumugiKindNone || !TsumugiIsNeeded()) return;

		BOOL safari = TsumugiIsSafari();

		// Every app keeps iOS's WebKit then, and Enable can't be changed, so it doesn't count.
		TsumugiProblem problem = TsumugiFindProblem();
		if (problem == TsumugiProblemLimited) {
			TsumugiLimitSystemCompiler();
			if (kind == TsumugiKindBrowser || kind == TsumugiKindInstalledApp) TsumugiStartFallback();
			if (safari) TsumugiShowNotice(problem);
			return;
		}

		if (!TsumugiIsEnabled()) return;

		if (problem) {
			if (safari) TsumugiShowNotice(problem);
			return;
		}

		if (TsumugiShowsHomeScreenWebsite()) TsumugiWaitForMessages();

		if (kind == TsumugiKindExtension) {
			TsumugiLimitSystemCompiler();
			return;
		}

		TsumugiReportPrepare();
		TsumugiReport(@"start");

		// Modoru looks for this and leaves out its own stand-ins for newer WebKit methods.
		setenv("TSUMUGI_WEBKIT", "17.7", 1);

		TsumugiSupportNewBlocks();

		if (kind == TsumugiKindBrowser) {
			BOOL switched = TsumugiSwitchStart(TsumugiLibraryFolder(), @[TSUMUGI_WEBKIT], nil);
			if (switched) {
				TsumugiFinishSwitch();
			} else {
				TsumugiLimitSystemCompiler();
				if (safari) TsumugiShowNotice(TsumugiProblemFailed);
			}
		} else {
			TsumugiSwitchOnFirstUse(TsumugiLibraryFolder(), TSUMUGI_WEBKIT, ^{
				TsumugiFinishSwitch();
			}, ^{
				TsumugiLimitSystemCompiler();
			});
		}

		TsumugiReport(@"ready");
	}
}
