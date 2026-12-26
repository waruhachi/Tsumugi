#import "TsumugiListController.h"

@implementation TsumugiListController

- (PSSpecifier *)groupWithTitle:(NSString *)title footer:(NSString *)footer {
	PSSpecifier *group = [PSSpecifier groupSpecifierWithName:title];
	if (footer) [group setProperty:footer forKey:@"footerText"];

	return group;
}

- (PSSpecifier *)switchWithTitle:(NSString *)title key:(NSString *)key standard:(BOOL)standard {
	PSSpecifier *specifier = [PSSpecifier preferenceSpecifierNamed:title target:self set:@selector(setSwitch:specifier:) get:@selector(readSwitch:) detail:nil cell:PSSwitchCell edit:nil];
	specifier.identifier = key;
	[specifier setProperty:@(standard) forKey:@"standard"];
	[specifier setProperty:@YES forKey:@"enabled"];

	return specifier;
}

- (PSSpecifier *)linkWithTitle:(NSString *)title controller:(Class)controller {
	PSSpecifier *specifier = [PSSpecifier preferenceSpecifierNamed:title target:self set:NULL get:NULL detail:controller cell:PSLinkCell edit:nil];
	[specifier setProperty:@YES forKey:@"enabled"];

	return specifier;
}

- (PSSpecifier *)buttonWithTitle:(NSString *)title action:(SEL)action {
	PSSpecifier *specifier = [PSSpecifier preferenceSpecifierNamed:title target:self set:NULL get:NULL detail:nil cell:PSButtonCell edit:nil];
	specifier.buttonAction = action;
	[specifier setProperty:@YES forKey:@"enabled"];

	return specifier;
}

- (NSNumber *)readSwitch:(PSSpecifier *)specifier {
	return @(TsumugiSettingIsOn(TsumugiStoredSettings(), specifier.identifier, [[specifier propertyForKey:@"standard"] boolValue]));
}

- (void)setSwitch:(NSNumber *)value specifier:(PSSpecifier *)specifier {
	[self store:value forKey:specifier.identifier];
}

- (void)store:(id)value forKey:(NSString *)key {
	TsumugiAnswer answer = TsumugiStore(key, value);
	if (answer) [self showFailure:answer];
}

- (void)showFailure:(TsumugiAnswer)answer {
	UIAlertController *alert = [UIAlertController alertControllerWithTitle:TsumugiText(@"failure.title") message:[NSString stringWithFormat:TsumugiText(@"failure.message"), answer] preferredStyle:UIAlertControllerStyleAlert];
	[alert addAction:[UIAlertAction actionWithTitle:TsumugiText(@"common.ok") style:UIAlertActionStyleDefault handler:nil]];
	[self presentViewController:alert animated:YES completion:nil];
	[self reloadSpecifiers];
}

- (void)askWithTitle:(NSString *)title message:(NSString *)message action:(NSString *)action cancel:(NSString *)cancel then:(void (^)(void))then {
	UIAlertController *alert = [UIAlertController alertControllerWithTitle:TsumugiText(title) message:TsumugiText(message) preferredStyle:UIAlertControllerStyleAlert];
	[alert addAction:[UIAlertAction actionWithTitle:TsumugiText(cancel) style:UIAlertActionStyleCancel handler:^(UIAlertAction *chosen) {
		[self reloadSpecifiers];
	}]];
	[alert addAction:[UIAlertAction actionWithTitle:TsumugiText(action) style:UIAlertActionStyleDestructive handler:^(UIAlertAction *chosen) {
		then();
	}]];

	[self presentViewController:alert animated:YES completion:nil];
}

@end
