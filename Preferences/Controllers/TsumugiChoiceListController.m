#import "TsumugiChoiceListController.h"

@implementation TsumugiChoiceListController

- (NSString *)key {
	return nil;
}

- (NSString *)footer {
	return nil;
}

- (NSString *)standardTitle {
	return nil;
}

- (NSArray<NSArray<NSString *> *> *)choices {
	return @[];
}

- (NSString *)customMessage {
	return nil;
}

- (UIKeyboardType)customKeyboard {
	return UIKeyboardTypeASCIICapable;
}

- (BOOL)accepts:(NSString *)text {
	return TsumugiCleanSettings(@{self.key: text})[self.key] != nil;
}

- (NSString *)storedText {
	return TsumugiSettingText(TsumugiStoredSettings(), self.key);
}

- (BOOL)isCustom:(NSString *)text {
	if (!text) return NO;

	for (NSArray<NSString *> *choice in self.choices)
		if ([choice.firstObject isEqualToString:text]) return NO;

	return YES;
}

- (PSSpecifier *)choiceWithTitle:(NSString *)title value:(NSString *)value action:(SEL)action chosen:(BOOL)chosen {
	PSSpecifier *specifier = [self buttonWithTitle:title action:action];
	[specifier setProperty:@(chosen) forKey:@"chosen"];
	if (value) [specifier setProperty:value forKey:@"value"];

	return specifier;
}

- (NSArray *)specifiers {
	if (_specifiers) return _specifiers;

	NSString *stored = [self storedText];
	BOOL custom = [self isCustom:stored];
	NSString *customTitle = custom ? [NSString stringWithFormat:TsumugiText(@"choice.custom_value"), stored] : TsumugiText(@"choice.custom");

	NSMutableArray *specifiers = [NSMutableArray arrayWithObject:[self groupWithTitle:nil footer:self.footer]];
	[specifiers addObject:[self choiceWithTitle:self.standardTitle value:nil action:@selector(choose:) chosen:!stored]];
	for (NSArray<NSString *> *choice in self.choices)
		[specifiers addObject:[self choiceWithTitle:choice.lastObject value:choice.firstObject action:@selector(choose:) chosen:[choice.firstObject isEqualToString:stored]]];
	if (self.customMessage) [specifiers addObject:[self choiceWithTitle:customTitle value:nil action:@selector(askForText) chosen:custom]];

	_specifiers = specifiers;
	return _specifiers;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
	UITableViewCell *cell = [super tableView:tableView cellForRowAtIndexPath:indexPath];
	PSSpecifier *specifier = [self specifierAtIndex:[self indexForIndexPath:indexPath]];

	cell.accessoryType = [[specifier propertyForKey:@"chosen"] boolValue] ? UITableViewCellAccessoryCheckmark : UITableViewCellAccessoryNone;
	cell.textLabel.textColor = UIColor.labelColor;
	return cell;
}

- (void)choose:(PSSpecifier *)specifier {
	[self store:[specifier propertyForKey:@"value"] forKey:self.key];
	[self reloadSpecifiers];
}

- (void)askForText {
	UIAlertController *alert = [UIAlertController alertControllerWithTitle:TsumugiText(@"choice.custom") message:self.customMessage preferredStyle:UIAlertControllerStyleAlert];
	NSString *stored = [self storedText];
	BOOL custom = [self isCustom:stored];

	[alert addTextFieldWithConfigurationHandler:^(UITextField *field) {
		field.text = custom ? stored : nil;
		field.keyboardType = self.customKeyboard;
		field.autocorrectionType = UITextAutocorrectionTypeNo;
		field.autocapitalizationType = UITextAutocapitalizationTypeNone;
		field.smartQuotesType = UITextSmartQuotesTypeNo;
		field.smartDashesType = UITextSmartDashesTypeNo;
	}];

	[alert addAction:[UIAlertAction actionWithTitle:TsumugiText(@"common.cancel") style:UIAlertActionStyleCancel handler:nil]];
	[alert addAction:[UIAlertAction actionWithTitle:TsumugiText(@"common.save") style:UIAlertActionStyleDefault handler:^(UIAlertAction *chosen) {
		NSString *text = [alert.textFields.firstObject.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
		if ([self accepts:text]) [self store:text forKey:self.key];
		else
			[self showRefusal];
		[self reloadSpecifiers];
	}]];

	[self presentViewController:alert animated:YES completion:nil];
}

- (void)showRefusal {
	UIAlertController *alert = [UIAlertController alertControllerWithTitle:TsumugiText(@"choice.refused") message:self.customMessage preferredStyle:UIAlertControllerStyleAlert];
	[alert addAction:[UIAlertAction actionWithTitle:TsumugiText(@"common.ok") style:UIAlertActionStyleDefault handler:nil]];
	[self presentViewController:alert animated:YES completion:nil];
}

@end
