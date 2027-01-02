#import "TsumugiRuleListController.h"

@implementation TsumugiRuleListController

- (void)viewDidLoad {
	[super viewDidLoad];
	self.title = self.website;
}

- (NSArray<PSSpecifier *> *)rows {
	NSMutableArray<PSSpecifier *> *rows = [NSMutableArray arrayWithArray:@[
		[self groupWithTitle:nil footer:[NSString stringWithFormat:TsumugiText(@"rules.names_footer"), self.website]],
		[self switchWithTitle:TsumugiText(@"rules.subdomains") key:TSUMUGI_SETTING_SUBDOMAINS],
	]];

	[rows addObjectsFromArray:self.securityRows];
	[rows addObjectsFromArray:self.websiteRows];
	[rows addObjectsFromArray:@[
		[self groupWithTitle:nil footer:nil],
		[self destructiveButtonWithTitle:TsumugiText(@"rules.delete") action:@selector(askToDelete)],
	]];

	return rows;
}

- (void)askToDelete {
	// A text that is still being changed would bring the rule back.
	[self.view endEditing:YES];

	[self askWithTitle:TsumugiText(@"rules.delete_title") message:TsumugiText(@"rules.delete_message") action:TsumugiText(@"rules.delete") then:^{
		TsumugiAnswer answer = TsumugiRemoveRule(self.website);
		if (answer) [self finishWith:answer];
		else
			[self.navigationController popViewControllerAnimated:YES];
	}];
}

@end
