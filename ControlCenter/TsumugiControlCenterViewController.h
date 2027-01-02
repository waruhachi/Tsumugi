#pragma once

#import <UIKit/UIKit.h>
#import <notify.h>

#import "../Preferences/Helpers/TsumugiStore.h"
#import "../Preferences/Helpers/TsumugiText.h"
#import "../Preferences/Helpers/TsumugiValues.h"

@interface CCUIContentModuleContext : NSObject
// Answers right away while the device is unlocked, and on any thread.
- (void)requestAuthenticationWithCompletionHandler:(void (^)(BOOL allowed))handler;
@end

@interface CCUIMenuModuleItem : NSObject
@property (nonatomic, getter=isSelected) BOOL selected;
@property (nonatomic, readonly) NSString *identifier;

// The list closes if the handler returns YES.
- (instancetype)initWithTitle:(NSString *)title identifier:(NSString *)identifier handler:(BOOL (^)(void))handler;
@end

@interface CCUIButtonModuleViewController : UIViewController
@property (nonatomic, strong) UIImage *glyphImage;
@property (nonatomic, strong) UIColor *selectedGlyphColor;
@property (nonatomic, getter=isSelected) BOOL selected;
- (void)buttonTapped:(id)button forEvent:(UIEvent *)event;
@end

@interface CCUIMenuModuleViewController : CCUIButtonModuleViewController
@property (nonatomic, weak) CCUIContentModuleContext *contentModuleContext;
- (void)setMenuItems:(NSArray<CCUIMenuModuleItem *> *)items;
- (void)setUseIndentedLayout:(BOOL)indented;
- (UIImage *)leadingImageForMenuItem:(CCUIMenuModuleItem *)item;
- (UIImage *)trailingImageForMenuItem:(CCUIMenuModuleItem *)item;
- (void)willTransitionToExpandedContentMode:(BOOL)expanded;
@end

@interface TsumugiControlCenterViewController : CCUIMenuModuleViewController
@end
