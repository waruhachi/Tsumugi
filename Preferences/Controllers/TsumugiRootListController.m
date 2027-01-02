#import "TsumugiRootListController.h"

@implementation TsumugiRootListController

- (void)viewDidLoad {
	[super viewDidLoad];
	self.title = @"Tsumugi";
}

- (NSString *)enableFooter {
	if (!TsumugiIsNeeded()) return TsumugiText(@"enable.not_needed");

	switch (TsumugiFindProblem()) {
		case TsumugiProblemBlocked: return TsumugiText(@"enable.blocked");
		case TsumugiProblemLimited: return TsumugiText(@"enable.limited");
		case TsumugiProblemMissing: return TsumugiText(@"enable.missing");
		case TsumugiProblemChoicy: return TsumugiText(@"enable.choicy");
		default: return TsumugiText(@"enable.footer");
	}
}

- (NSArray<PSSpecifier *> *)rows {
	NSMutableArray<PSSpecifier *> *rows = [NSMutableArray arrayWithArray:@[
		[self groupWithTitle:nil footer:[self enableFooter]],
		[self switchWithTitle:TsumugiText(@"enable.title") key:TSUMUGI_SETTING_ENABLED],
	]];

	// Pages run in iOS's own WebKit then, so most other rows would show values that don't count.
	BOOL limited = TsumugiFindProblem() == TsumugiProblemLimited;
	if (!limited) [rows addObjectsFromArray:self.securityRows];

	// Below the other security settings, this is a group without a title, so it only gets a gap.
	[rows addObjectsFromArray:@[
		[self groupWithTitle:limited ? TsumugiText(@"security.title") : nil footer:TsumugiText(limited ? @"system.footer_limited" : @"system.footer")],
		[self switchWithTitle:TsumugiText(@"system.jit") key:TSUMUGI_SETTING_SYSTEM_COMPILER],
	]];
	if (limited) return rows;

	[rows addObjectsFromArray:self.websiteRows];

	// Without a rule, the button gets the title that the list would have.
	NSArray<NSString *> *websites = TsumugiStoredWebsites();
	if (websites.count) [rows addObject:[self groupWithTitle:TsumugiText(@"rules.title") footer:nil]];
	for (NSString *website in websites)
		[rows addObject:[self linkToWebsite:website]];

	[rows addObjectsFromArray:@[
		[self groupWithTitle:websites.count ? nil : TsumugiText(@"rules.title") footer:TsumugiText(@"rules.footer")],
		[self buttonWithTitle:TsumugiText(@"rules.add") action:@selector(askForWebsite)],
		[self groupWithTitle:nil footer:nil],
		[self destructiveButtonWithTitle:TsumugiText(@"reset.title") action:@selector(askToReset)],
	]];

	return rows;
}

- (BOOL)isAvailable:(PSSpecifier *)specifier {
	TsumugiProblem problem = TsumugiFindProblem();
	if ([specifier.identifier isEqualToString:TSUMUGI_SETTING_ENABLED]) return !problem;
	if ([specifier.identifier isEqualToString:TSUMUGI_SETTING_SYSTEM_COMPILER] && problem == TsumugiProblemLimited) return YES;

	return [super isAvailable:specifier];
}

// While Tsumugi can't run, Enable shows as off. On iOS 17 it still adds functions to pages, whatever is stored. What is stored stays, so everything comes back by itself.
- (NSNumber *)readSwitch:(PSSpecifier *)specifier {
	TsumugiProblem problem = TsumugiFindProblem();
	if ([specifier.identifier isEqualToString:TSUMUGI_SETTING_ENABLED] && problem) return @(problem == TsumugiProblemLimited);

	return [super readSwitch:specifier];
}

- (PSSpecifier *)linkToWebsite:(NSString *)website {
	PSSpecifier *link = [self rowWithTitle:website type:PSLinkCell set:NULL get:NULL];
	link.detailControllerClass = TsumugiRuleListController.class;
	link.identifier = website;
	[link setProperty:website forKey:@"website"];
	return link;
}

- (void)askForWebsite {
	[self.view endEditing:YES];

	UIAlertController *alert = [UIAlertController alertControllerWithTitle:TsumugiText(@"rules.add") message:TsumugiText(@"rules.add_message") preferredStyle:UIAlertControllerStyleAlert];
	[alert addTextFieldWithConfigurationHandler:^(UITextField *field) {
		field.placeholder = @"example.com";
		field.keyboardType = UIKeyboardTypeURL;
		field.autocapitalizationType = UITextAutocapitalizationTypeNone;
		field.autocorrectionType = UITextAutocorrectionTypeNo;
		field.clearButtonMode = UITextFieldViewModeWhileEditing;
	}];

	__weak UIAlertController *shown = alert;
	[alert addAction:[UIAlertAction actionWithTitle:TsumugiText(@"common.cancel") style:UIAlertActionStyleCancel handler:nil]];
	[alert addAction:[UIAlertAction actionWithTitle:TsumugiText(@"rules.add_action") style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
		[self addWebsite:shown.textFields.firstObject.text];
	}]];

	[self presentViewController:alert animated:YES completion:nil];
}

- (void)addWebsite:(NSString *)text {
	NSString *website = TsumugiWebsiteFromText(text);
	if (!website) {
		[self showTitle:TsumugiText(@"rules.wrong_title") message:TsumugiText(@"rules.wrong_message")];
		return;
	}

	TsumugiAnswer answer = TsumugiAddRule(website);
	[self finishWith:answer];
	if (answer) return;

	TsumugiRuleListController *page = [[TsumugiRuleListController alloc] init];
	page.specifier = [self linkToWebsite:website];
	page.rootController = self.rootController;
	page.parentController = self;
	[self.navigationController pushViewController:page animated:YES];
}

- (NSString *)websiteAt:(NSIndexPath *)indexPath {
	PSSpecifier *specifier = [self specifierAtIndex:[self indexForIndexPath:indexPath]];
	return [self isAvailable:specifier] ? [specifier propertyForKey:@"website"] : nil;
}

- (BOOL)tableView:(UITableView *)tableView canEditRowAtIndexPath:(NSIndexPath *)indexPath {
	return [self websiteAt:indexPath] != nil;
}

- (UITableViewCellEditingStyle)tableView:(UITableView *)tableView editingStyleForRowAtIndexPath:(NSIndexPath *)indexPath {
	return [self websiteAt:indexPath] ? UITableViewCellEditingStyleDelete : UITableViewCellEditingStyleNone;
}

- (void)tableView:(UITableView *)tableView commitEditingStyle:(UITableViewCellEditingStyle)style forRowAtIndexPath:(NSIndexPath *)indexPath {
	NSString *website = [self websiteAt:indexPath];
	if (style == UITableViewCellEditingStyleDelete && website) [self finishWith:TsumugiRemoveRule(website)];
}

- (void)askToReset {
	// A text that is still being changed would be saved after the reset.
	[self.view endEditing:YES];

	[self askWithTitle:TsumugiText(@"reset.title") message:TsumugiText(@"reset.message") action:TsumugiText(@"reset.action") then:^{
		[self finishWith:TsumugiStoreSettings(@{})];
	}];
}

@end
