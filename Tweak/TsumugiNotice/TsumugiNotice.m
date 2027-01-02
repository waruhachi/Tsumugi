#import "TsumugiNotice.h"

// The last notice, in Safari's own preferences.
static NSString *const TsumugiNoticeShown = @"TsumugiNoticeShown";

// Safari can open an alert or a sheet of its own right after it starts.
static const NSTimeInterval TsumugiNoticeDelay = 1;

static NSString *TsumugiNoticeKey(TsumugiProblem problem) {
	switch (problem) {
		case TsumugiProblemBlocked: return @"notice.blocked";
		case TsumugiProblemLimited: return @"notice.limited";
		case TsumugiProblemMissing: return @"notice.missing";
		case TsumugiProblemChoicy: return @"notice.choicy";
		case TsumugiProblemFailed: return @"notice.failed";
		case TsumugiProblemNone: return nil;
	}
}

// Every install writes the file again, so the time it last changed tells one install from the next.
static NSString *TsumugiNoticeRecord(NSString *key, NSString *folder) {
	struct stat info = {0};
	stat([folder stringByAppendingPathComponent:@"Info.plist"].fileSystemRepresentation, &info);

	return [NSString stringWithFormat:@"%@ %ld", key, info.st_ctimespec.tv_sec];
}

static BOOL TsumugiIsPresenting(UIViewController *controller) {
	if (controller.presentedViewController) return YES;

	for (UIViewController *child in controller.childViewControllers)
		if (TsumugiIsPresenting(child)) return YES;

	return NO;
}

// Safari draws a page's own messages inside the tab and presents nothing for them. On iOS 14 the view's name starts with an underscore.
static BOOL TsumugiShowsPageMessage(UIView *view) {
	if ([NSStringFromClass(view.class) hasSuffix:@"SFDialogView"]) return YES;

	for (UIView *subview in view.subviews)
		if (TsumugiShowsPageMessage(subview)) return YES;

	return NO;
}

// Nothing while the scene isn't active or already shows a message or a sheet.
static UIViewController *TsumugiNoticePresenter(UIWindowScene *scene) {
	if (![scene isKindOfClass:UIWindowScene.class] || scene.activationState != UISceneActivationStateForegroundActive) return nil;

	UIViewController *presenter = nil;
	for (UIWindow *window in scene.windows) {
		if (TsumugiIsPresenting(window.rootViewController) || TsumugiShowsPageMessage(window)) return nil;
		if (window.isKeyWindow) presenter = window.rootViewController;
	}

	return presenter;
}

void TsumugiShowNotice(TsumugiProblem problem) {
	NSString *folder = jbroot(@"/Library/PreferenceBundles/TsumugiPreferences.bundle");
	NSString *key = TsumugiNoticeKey(problem);
	NSString *record = TsumugiNoticeRecord(key, folder);
	if ([[NSUserDefaults.standardUserDefaults stringForKey:TsumugiNoticeShown] isEqualToString:record]) return;

	__block id observer = [NSNotificationCenter.defaultCenter addObserverForName:UISceneDidActivateNotification object:nil queue:nil usingBlock:^(NSNotification *notification) {
		dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(TsumugiNoticeDelay * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
			UIViewController *presenter = observer ? TsumugiNoticePresenter(notification.object) : nil;
			NSBundle *texts = presenter ? [NSBundle bundleWithPath:folder] : nil;
			if (!texts) return;

			[NSNotificationCenter.defaultCenter removeObserver:observer];
			observer = nil;

			UIAlertController *alert = [UIAlertController alertControllerWithTitle:[texts localizedStringForKey:problem == TsumugiProblemLimited ? @"notice.limited_title" : @"notice.title" value:nil table:nil] message:[texts localizedStringForKey:key value:nil table:nil] preferredStyle:UIAlertControllerStyleAlert];
			[alert addAction:[UIAlertAction actionWithTitle:[texts localizedStringForKey:@"common.ok" value:nil table:nil] style:UIAlertActionStyleDefault handler:nil]];
			[presenter presentViewController:alert animated:YES completion:^{
				[NSUserDefaults.standardUserDefaults setObject:record forKey:TsumugiNoticeShown];
			}];
		});
	}];
}
