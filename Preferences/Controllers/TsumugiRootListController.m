#import "TsumugiRootListController.h"

@implementation TsumugiRootListController

- (NSArray *)specifiers {
	if (_specifiers) return _specifiers;

	NSString *compiler = TsumugiSettingText(TsumugiStoredSettings(), TSUMUGI_SETTING_COMPILER);
	BOOL full = [compiler isEqualToString:TSUMUGI_COMPILER_FULL];
	NSString *securityFooter = full ? @"security.footer_full" : compiler ? @"security.footer_basic"
																		 : @"security.footer";

	PSSpecifier *webAssembly = [self switchWithTitle:TsumugiText(@"security.webassembly") key:TSUMUGI_SETTING_WEBASSEMBLY standard:NO];
	[webAssembly setProperty:@(full) forKey:@"enabled"];

	NSMutableArray *specifiers = [NSMutableArray array];
	if (!TsumugiIsNeeded()) [specifiers addObject:[self groupWithTitle:nil footer:TsumugiText(@"general.not_needed")]];
	else if (TsumugiIsBlocked())
		[specifiers addObject:[self groupWithTitle:nil footer:TsumugiText(@"general.blocked")]];

	[specifiers addObjectsFromArray:@[
		[self groupWithTitle:TsumugiText(@"security.title") footer:TsumugiText(securityFooter)],
		[self linkWithTitle:TsumugiText(@"jit.title") controller:TsumugiCompilerListController.class],
		webAssembly,
		[self groupWithTitle:TsumugiText(@"websites.title") footer:TsumugiText(@"general.footer")],
		[self switchWithTitle:TsumugiText(@"websites.webgl") key:TSUMUGI_SETTING_WEBGL standard:YES],
		[self switchWithTitle:TsumugiText(@"websites.calls") key:TSUMUGI_SETTING_CALLS standard:YES],
		[self groupWithTitle:nil footer:nil],
		[self buttonWithTitle:TsumugiText(@"reset.title") action:@selector(askToReset)],
	]];

	_specifiers = specifiers;
	return _specifiers;
}

- (void)viewDidLoad {
	[super viewDidLoad];
	self.title = @"Tsumugi";
}

- (void)viewWillAppear:(BOOL)animated {
	[super viewWillAppear:animated];
	[self reloadSpecifiers];
}

- (void)askToReset {
	[self askWithTitle:@"reset.title" message:@"reset.message" action:@"reset.action" cancel:@"common.cancel" then:^{
		TsumugiAnswer answer = TsumugiResetStore();
		if (answer) [self showFailure:answer];
		else
			[self reloadSpecifiers];
	}];
}

@end
