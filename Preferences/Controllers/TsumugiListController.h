#pragma once

#import <Preferences/PSListController.h>
#import <Preferences/PSSpecifier.h>
#import <UIKit/UIKit.h>

#import "../Helpers/TsumugiStore.h"
#import "../Helpers/TsumugiText.h"

@interface TsumugiListController : PSListController
- (PSSpecifier *)groupWithTitle:(NSString *)title footer:(NSString *)footer;
- (PSSpecifier *)switchWithTitle:(NSString *)title key:(NSString *)key standard:(BOOL)standard;
- (PSSpecifier *)linkWithTitle:(NSString *)title controller:(Class)controller;
- (PSSpecifier *)buttonWithTitle:(NSString *)title action:(SEL)action;

- (NSNumber *)readSwitch:(PSSpecifier *)specifier;
- (void)setSwitch:(NSNumber *)value specifier:(PSSpecifier *)specifier;
- (void)store:(id)value forKey:(NSString *)key;
- (void)showFailure:(TsumugiAnswer)answer;

// Takes the names of the texts. Cancelling reads the settings again, so a switch goes back.
- (void)askWithTitle:(NSString *)title message:(NSString *)message action:(NSString *)action cancel:(NSString *)cancel then:(void (^)(void))then;
@end
