#import "TsumugiUserAgentListController.h"

@implementation TsumugiUserAgentListController

- (void)viewDidLoad {
	[super viewDidLoad];
	self.title = TsumugiText(@"agent.title");
}

- (NSString *)key {
	return TSUMUGI_SETTING_USER_AGENT;
}

- (NSString *)footer {
	return TsumugiText(@"agent.footer");
}

- (NSString *)standardTitle {
	return TsumugiText(@"agent.standard");
}

- (NSArray<NSArray<NSString *> *> *)choices {
	return @[
		@[@"Mozilla/5.0 (iPhone; CPU iPhone OS 17_7 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.7 Mobile/15E148 Safari/604.1", TsumugiText(@"agent.iphone")],
		@[@"Mozilla/5.0 (iPad; CPU OS 17_7 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.7 Mobile/15E148 Safari/604.1", TsumugiText(@"agent.ipad")],
		@[@"Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.7 Safari/605.1.15", TsumugiText(@"agent.mac")],
	];
}

- (NSString *)customMessage {
	return TsumugiText(@"agent.custom_message");
}

@end
