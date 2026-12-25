#pragma once

#import <Preferences/PSTableCell.h>

#import "TsumugiListController.h"

// A list with one checkmark: the standard choice, some fixed ones, and one the user types in if there is a customMessage.
@interface TsumugiChoiceListController : TsumugiListController
@property (nonatomic, readonly) NSString *key;
@property (nonatomic, readonly) NSString *footer;
@property (nonatomic, readonly) NSString *standardTitle;
@property (nonatomic, readonly) NSArray<NSArray<NSString *> *> *choices;
@property (nonatomic, readonly) NSString *customMessage;
@property (nonatomic, readonly) UIKeyboardType customKeyboard;

- (void)choose:(PSSpecifier *)specifier;
- (BOOL)accepts:(NSString *)text;
@end
