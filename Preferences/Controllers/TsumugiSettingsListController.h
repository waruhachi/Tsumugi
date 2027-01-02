#pragma once

#import "../../Shared/TsumugiDevice/TsumugiDevice.h"
#import "../Helpers/TsumugiValues.h"
#import "TsumugiListController.h"

// The groups that the main page and the page of a rule both have.
@interface TsumugiSettingsListController : TsumugiListController <UITextViewDelegate>
// The website whose rule this page changes, or nil for the settings of all websites.
@property (nonatomic, copy, readonly) NSString *website;

@property (nonatomic, copy, readonly) NSArray<PSSpecifier *> *securityRows;

// Web features and user agent.
@property (nonatomic, copy, readonly) NSArray<PSSpecifier *> *websiteRows;

- (PSSpecifier *)switchWithTitle:(NSString *)title key:(NSString *)key;

// What the switch shows.
- (NSNumber *)readSwitch:(PSSpecifier *)specifier;
@end
