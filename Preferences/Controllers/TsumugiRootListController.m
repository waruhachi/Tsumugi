#import "TsumugiRootListController.h"

@implementation TsumugiRootListController

- (NSArray *)specifiers {
	if (_specifiers) return _specifiers;

	NSString *compiler = TsumugiSettingText(TsumugiStoredSettings(), TSUMUGI_SETTING_COMPILER);
	BOOL full = [compiler isEqualToString:TSUMUGI_COMPILER_FULL];
	NSString *securityFooter = full ? @"security.footer_full" : compiler ? @"security.footer_basic"
																		 : @"security.footer";

	NSString *generalFooter = !TsumugiIsNeeded() ? @"general.not_needed" : TsumugiIsBlocked() ? @"general.blocked"
																							  : @"general.footer";

	PSSpecifier *webAssembly = [self switchWithTitle:TsumugiText(@"security.webassembly") key:TSUMUGI_SETTING_WEBASSEMBLY standard:NO];
	[webAssembly setProperty:@(full) forKey:@"enabled"];

	_specifiers = [@[
		[self groupWithTitle:nil footer:TsumugiText(generalFooter)],
		[self switchWithTitle:TsumugiText(@"general.enabled") key:TSUMUGI_SETTING_ENABLED standard:YES],
		[self linkWithTitle:TsumugiText(@"apps.title") controller:TsumugiAppsListController.class],
		[self groupWithTitle:TsumugiText(@"websites.title") footer:nil],
		[self linkWithTitle:TsumugiText(@"version.title") controller:TsumugiVersionListController.class],
		[self linkWithTitle:TsumugiText(@"agent.title") controller:TsumugiUserAgentListController.class],
		[self switchWithTitle:TsumugiText(@"websites.webgl") key:TSUMUGI_SETTING_WEBGL standard:YES],
		[self switchWithTitle:TsumugiText(@"websites.calls") key:TSUMUGI_SETTING_CALLS standard:YES],
		[self groupWithTitle:TsumugiText(@"security.title") footer:TsumugiText(securityFooter)],
		[self linkWithTitle:TsumugiText(@"jit.title") controller:TsumugiCompilerListController.class],
		webAssembly,
		[self groupWithTitle:nil footer:nil],
		[self buttonWithTitle:TsumugiText(@"reset.title") action:@selector(askToReset)],
	] mutableCopy];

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
		if (!TsumugiResetStore()) [self showFailure];
		else
			[self reloadSpecifiers];
	}];
}

@end
