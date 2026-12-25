#import "TsumugiVersionListController.h"

@implementation TsumugiVersionListController

- (void)viewDidLoad {
	[super viewDidLoad];
	self.title = TsumugiText(@"version.title");
}

- (NSString *)key {
	return TSUMUGI_SETTING_VERSION;
}

- (NSString *)footer {
	return TsumugiText(@"version.footer");
}

- (NSString *)standardTitle {
	return [NSString stringWithFormat:TsumugiText(@"version.standard"), UIDevice.currentDevice.systemVersion];
}

- (NSArray<NSArray<NSString *> *> *)choices {
	return @[@[@"17.7", TsumugiText(@"version.engine")]];
}

- (NSString *)customMessage {
	return TsumugiText(@"version.custom_message");
}

- (UIKeyboardType)customKeyboard {
	return UIKeyboardTypeNumbersAndPunctuation;
}

@end
