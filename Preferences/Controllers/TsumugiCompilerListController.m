#import "TsumugiCompilerListController.h"

@implementation TsumugiCompilerListController

- (void)viewDidLoad {
	[super viewDidLoad];
	self.title = TsumugiText(@"jit.title");
}

- (NSString *)key {
	return TSUMUGI_SETTING_COMPILER;
}

- (NSString *)footer {
	return TsumugiText(@"jit.footer");
}

- (NSString *)standardTitle {
	return TsumugiText(@"jit.off");
}

- (NSArray<NSArray<NSString *> *> *)choices {
	return @[@[TSUMUGI_COMPILER_BASIC, TsumugiText(@"jit.basic")], @[TSUMUGI_COMPILER_FULL, TsumugiText(@"jit.full")]];
}

- (void)choose:(PSSpecifier *)specifier {
	NSString *chosen = [specifier propertyForKey:@"value"];
	NSString *stored = TsumugiSettingText(TsumugiStoredSettings(), self.key);
	if (!chosen || [chosen isEqualToString:stored]) {
		[super choose:specifier];
		return;
	}

	if ([chosen isEqualToString:TSUMUGI_COMPILER_BASIC]) {
		[self askWithTitle:@"jit.basic_title" message:@"jit.basic_message" action:@"jit.basic_action" cancel:@"common.cancel" then:^{
			[super choose:specifier];
		}];
		return;
	}

	// Two questions, because one is easy to tap away without reading.
	[self askWithTitle:@"jit.first_title" message:@"jit.first_message" action:@"jit.first_action" cancel:@"common.cancel" then:^{
		[self askWithTitle:@"jit.second_title" message:@"jit.second_message" action:@"jit.second_action" cancel:@"common.cancel" then:^{
			[super choose:specifier];
		}];
	}];
}

@end
