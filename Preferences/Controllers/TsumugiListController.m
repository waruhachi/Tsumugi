#import "TsumugiListController.h"

@implementation TsumugiListController

- (void)viewWillAppear:(BOOL)animated {
	[super viewWillAppear:animated];
	[self reloadSpecifiers];
}

- (void)viewWillDisappear:(BOOL)animated {
	[self.view endEditing:YES];
	[super viewWillDisappear:animated];
}

- (PSSpecifier *)groupWithTitle:(NSString *)title footer:(NSString *)footer {
	PSSpecifier *group = [PSSpecifier groupSpecifierWithName:title];
	if (footer) [group setProperty:footer forKey:@"footerText"];

	return group;
}

- (PSSpecifier *)rowWithTitle:(NSString *)title type:(PSCellType)type set:(SEL)set get:(SEL)get {
	PSSpecifier *specifier = [PSSpecifier preferenceSpecifierNamed:title target:self set:set get:get detail:nil cell:type edit:nil];
	[specifier setProperty:@YES forKey:@"enabled"];
	return specifier;
}

- (PSSpecifier *)buttonWithTitle:(NSString *)title action:(SEL)action {
	PSSpecifier *specifier = [self rowWithTitle:title type:PSButtonCell set:NULL get:NULL];
	specifier.buttonAction = action;
	return specifier;
}

- (PSSpecifier *)destructiveButtonWithTitle:(NSString *)title action:(SEL)action {
	PSSpecifier *specifier = [self buttonWithTitle:title action:action];
	[specifier setProperty:TsumugiDestructiveCell.class forKey:@"cellClass"];
	return specifier;
}

- (BOOL)isAvailable:(PSSpecifier *)specifier {
	return YES;
}

- (NSArray<PSSpecifier *> *)rows {
	return @[];
}

- (void)readSettings {
	_settings = TsumugiStoredSettings();

	for (PSSpecifier *specifier in _specifiers)
		if (specifier.cellType != PSGroupCell) [specifier setProperty:@([self isAvailable:specifier]) forKey:@"enabled"];
}

- (NSArray *)specifiers {
	if (_specifiers) return _specifiers;

	_specifiers = [self.rows mutableCopy];
	[self readSettings];
	return _specifiers;
}

- (void)refresh {
	[self readSettings];

	// The table prepares rows before they are visible, so asking it for the visible ones would leave some out.
	for (PSSpecifier *specifier in _specifiers) {
		PSTableCell *cell = specifier.cellType == PSGroupCell ? nil : [self cachedCellForSpecifier:specifier];
		[cell refreshCellContentsWithSpecifier:specifier];
		cell.cellEnabled = [[specifier propertyForKey:@"enabled"] boolValue];
	}

	// A text can take more or fewer lines now.
	[self.table performBatchUpdates:nil completion:nil];
}

- (void)store:(NSDictionary<NSString *, id> *)settings {
	TsumugiAnswer answer = TsumugiStoreSettings(settings);
	if (answer) [self showFailure:answer];

	[self refresh];
}

- (void)finishWith:(TsumugiAnswer)answer {
	if (answer) [self showFailure:answer];

	[self reloadSpecifiers];
}

- (void)showFailure:(TsumugiAnswer)answer {
	[self showTitle:TsumugiText(@"failure.title") message:TsumugiFailureText(answer)];
}

- (void)showTitle:(NSString *)title message:(NSString *)message {
	UIAlertController *alert = [UIAlertController alertControllerWithTitle:title message:message preferredStyle:UIAlertControllerStyleAlert];
	[alert addAction:[UIAlertAction actionWithTitle:TsumugiText(@"common.ok") style:UIAlertActionStyleDefault handler:nil]];

	// This page may already be on its way out.
	UIViewController *presenter = self.navigationController ?: self;
	[presenter presentViewController:alert animated:YES completion:nil];
}

- (void)askWithTitle:(NSString *)title message:(NSString *)message action:(NSString *)action then:(void (^)(void))then {
	UIAlertController *alert = [UIAlertController alertControllerWithTitle:title message:message preferredStyle:UIAlertControllerStyleAlert];
	[alert addAction:[UIAlertAction actionWithTitle:TsumugiText(@"common.cancel") style:UIAlertActionStyleCancel handler:^(UIAlertAction *chosen) {
		[self refresh];
	}]];
	[alert addAction:[UIAlertAction actionWithTitle:action style:UIAlertActionStyleDestructive handler:^(UIAlertAction *chosen) {
		then();
	}]];

	[self presentViewController:alert animated:YES completion:nil];
}

@end
