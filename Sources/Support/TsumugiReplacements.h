#pragma once

#import <CoreGraphics/CoreGraphics.h>
#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <objc/runtime.h>

#import "TsumugiLibraries.h"
#import "TsumugiVisibility.h"

#define TSUMUGI_EXPORT __attribute__((visibility("default")))

extern void cccurve25519(uint8_t *output, const uint8_t *secretKey, const uint8_t *base);

TSUMUGI_EXPORT extern const CFStringRef TsumugiAttributeSharingGroup;
TSUMUGI_EXPORT extern NSString *const TsumugiContentTypeCellularEID;
TSUMUGI_EXPORT extern NSString *const TsumugiContentTypeCellularIMEI;
TSUMUGI_EXPORT OSStatus TsumugiImageDecodingOption(void);
TSUMUGI_EXPORT void *TsumugiMissingObject(void);
TSUMUGI_EXPORT int TsumugiMakeCurve25519PublicKey(uint8_t *publicKey, const uint8_t *secretKey);
TSUMUGI_EXPORT int TsumugiMakeCurve25519KeyPair(void *random, uint8_t *publicKey, uint8_t *secretKey);

TSUMUGI_EXPORT
@interface TsumugiInstallAttributionService : NSObject
+ (instancetype)sharedInstance;
- (void)addInstallWebAttributionParamsWithConfig:(id)configuration completionHandler:(void (^)(NSError *error))completionHandler;
@end

TSUMUGI_EXPORT
@interface TsumugiVisibilityPropagationView : UIView
- (instancetype)initWithFrame:(CGRect)frame pid:(pid_t)processIdentifier environmentIdentifier:(NSString *)environmentIdentifier;
@end

// Stands in for BrowserEngineKit classes that only browser apps use. Allocating one gives nil.
TSUMUGI_EXPORT
@interface TsumugiMissingClass : NSObject
@end

// Takes the place of iOS 17.4's browser extension processes and reaches the same helpers over XPC.
TSUMUGI_EXPORT
@interface TsumugiHelperProcess : NSObject
@end

TSUMUGI_EXPORT
@interface TsumugiScrollView : UIScrollView
@property (nonatomic) BOOL transfersHorizontalScrollingToParent;
@property (nonatomic) BOOL transfersVerticalScrollingToParent;
@end

TSUMUGI_EXPORT
@interface TsumugiTextSuggestion : NSObject
@property (nonatomic, readonly, copy) NSString *inputText;
- (instancetype)initWithInputText:(NSString *)inputText;
@end
