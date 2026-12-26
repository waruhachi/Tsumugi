#import "TsumugiCompilerListController.h"

@implementation TsumugiCompilerListController

- (void)viewDidLoad {
	[super viewDidLoad];
	self.title = TsumugiText(@"jit.title");
}

- (PSSpecifier *)choiceWithTitle:(NSString *)title value:(NSString *)value {
	NSString *stored = TsumugiSettingText(TsumugiStoredSettings(), TSUMUGI_SETTING_COMPILER);
	PSSpecifier *specifier = [self buttonWithTitle:title action:@selector(choose:)];
	[specifier setProperty:@(value ? [value isEqualToString:stored] : !stored) forKey:@"chosen"];
	if (value) [specifier setProperty:value forKey:@"value"];

	return specifier;
}

- (NSArray *)specifiers {
	if (_specifiers) return _specifiers;

	_specifiers = [@[
		[self groupWithTitle:nil footer:TsumugiText(@"jit.footer")],
		[self choiceWithTitle:TsumugiText(@"jit.off") value:nil],
		[self choiceWithTitle:TsumugiText(@"jit.basic") value:TSUMUGI_COMPILER_BASIC],
		[self choiceWithTitle:TsumugiText(@"jit.full") value:TSUMUGI_COMPILER_FULL],
	] mutableCopy];

	return _specifiers;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
	UITableViewCell *cell = [super tableView:tableView cellForRowAtIndexPath:indexPath];
	PSSpecifier *specifier = [self specifierAtIndex:[self indexForIndexPath:indexPath]];

	cell.accessoryType = [[specifier propertyForKey:@"chosen"] boolValue] ? UITableViewCellAccessoryCheckmark : UITableViewCellAccessoryNone;
	cell.textLabel.textColor = UIColor.labelColor;
	return cell;
}

- (void)storeCompiler:(NSString *)compiler {
	[self store:compiler forKey:TSUMUGI_SETTING_COMPILER];
	[self reloadSpecifiers];
}

- (void)choose:(PSSpecifier *)specifier {
	NSString *chosen = [specifier propertyForKey:@"value"];
	NSString *stored = TsumugiSettingText(TsumugiStoredSettings(), TSUMUGI_SETTING_COMPILER);
	if (!chosen || [chosen isEqualToString:stored]) {
		[self storeCompiler:chosen];
		return;
	}

	if ([chosen isEqualToString:TSUMUGI_COMPILER_BASIC]) {
		[self askWithTitle:@"jit.basic_title" message:@"jit.basic_message" action:@"jit.basic_action" cancel:@"common.cancel" then:^{
			[self storeCompiler:chosen];
		}];
		return;
	}

	// Two questions, because one is easy to tap away without reading.
	[self askWithTitle:@"jit.first_title" message:@"jit.first_message" action:@"jit.first_action" cancel:@"common.cancel" then:^{
		[self askWithTitle:@"jit.second_title" message:@"jit.second_message" action:@"jit.second_action" cancel:@"common.cancel" then:^{
			[self storeCompiler:chosen];
		}];
	}];
}

@end
