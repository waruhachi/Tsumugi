#import "TsumugiControlCenterModule.h"

@implementation TsumugiControlCenterModule {
	TsumugiControlCenterViewController *_controller;
	// The controller's reference is weak and Control Center keeps none, so without this one a tap does nothing.
	CCUIContentModuleContext *_context;
}

- (instancetype)init {
	if ((self = [super init])) _controller = [[TsumugiControlCenterViewController alloc] initWithNibName:nil bundle:nil];

	return self;
}

- (void)setContentModuleContext:(CCUIContentModuleContext *)context {
	_context = context;
	_controller.contentModuleContext = context;
}

- (UIViewController<CCUIContentModuleContentViewController> *)contentViewController {
	return (UIViewController<CCUIContentModuleContentViewController> *)_controller;
}

- (UIViewController *)backgroundViewController {
	return nil;
}

@end
