#import "TsumugiVisibility.h"

UIView *TsumugiCreateVisibilityView(pid_t process, NSString *environment) {
	Class viewClass = NSClassFromString(@"_UIVisibilityPropagationView");
	Class targetClass = NSClassFromString(@"RBSTarget");
	if (![viewClass instancesRespondToSelector:@selector(setVisibilityTarget:)] || ![targetClass respondsToSelector:@selector(targetWithPid:environmentIdentifier:)]) return nil;

	_UIVisibilityPropagationView *view = [[viewClass alloc] init];
	[view setVisibilityTarget:[targetClass targetWithPid:process environmentIdentifier:environment]];
	[view setVisibilityPropagationEnabled:YES];

	return view;
}

@implementation TsumugiVisibilityInteraction {
	xpc_connection_t _connection;
	UIView *_visibilityView;
}

@synthesize view = _view;

- (instancetype)initWithConnection:(xpc_connection_t)connection {
	if ((self = [super init])) _connection = connection;

	return self;
}

// WebKit asks for this while the process is still starting, and the connection only knows the process after its first answer.
- (void)addVisibilityViewWithAttempts:(NSUInteger)attempts {
	UIView *view = _view;
	if (!view || _visibilityView || !attempts) return;

	pid_t process = TsumugiConnectionProcess(_connection);
	if (process) {
		_visibilityView = TsumugiCreateVisibilityView(process, @"Tsumugi");
		if (_visibilityView) [view addSubview:_visibilityView];
		return;
	}

	__weak TsumugiVisibilityInteraction *interaction = self;
	dispatch_after(dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC / 10), dispatch_get_main_queue(), ^{
		[interaction addVisibilityViewWithAttempts:attempts - 1];
	});
}

- (void)willMoveToView:(UIView *)view {
	[_visibilityView removeFromSuperview];
	_visibilityView = nil;
}

- (void)didMoveToView:(UIView *)view {
	_view = view;
	[self addVisibilityViewWithAttempts:100];
}

@end
