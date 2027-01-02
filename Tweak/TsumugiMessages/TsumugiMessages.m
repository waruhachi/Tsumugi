#import "TsumugiMessages.h"

static const NSTimeInterval TsumugiMessageTime = 20;

static void TsumugiStayAwake(UIApplication *application) {
	__block UIBackgroundTaskIdentifier task = UIBackgroundTaskInvalid;
	void (^end)(void) = ^{
		if (task == UIBackgroundTaskInvalid) return;

		[application endBackgroundTask:task];
		task = UIBackgroundTaskInvalid;
	};

	task = [application beginBackgroundTaskWithName:@"Tsumugi messages" expirationHandler:end];
	dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(TsumugiMessageTime * NSEC_PER_SEC)), dispatch_get_main_queue(), end);
}

void TsumugiWaitForMessages(void) {
	// Websites can't get messages before.
	if (@available(iOS 16.4, *)) {
		[NSNotificationCenter.defaultCenter addObserverForName:UIApplicationDidFinishLaunchingNotification object:nil queue:nil usingBlock:^(NSNotification *notification) {
			TsumugiStayAwake(notification.object);
		}];
	}
}
