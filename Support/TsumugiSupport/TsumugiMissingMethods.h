#pragma once

#import <AVFoundation/AVFoundation.h>
#import <CommonCrypto/CommonDigest.h>
#import <UIKit/UIKit.h>
#import <WebKit/WebKit.h>
#import <dlfcn.h>
#import <objc/runtime.h>
#import <xpc/xpc.h>

#import "TsumugiPreferences.h"

typedef struct {
	float minimum;
	float maximum;
	float preferred;
} TsumugiFrameRateRange;

@protocol TsumugiDatabaseContext
- (id)addDatabaseChangeObserver4WebKit:(void (^)(xpc_object_t database))handler;
- (void)removeDatabaseChangeObserver4WebKit:(id)observer;
@end

@protocol TsumugiMenuDelegate <NSObject>
- (UITargetedPreview *)contextMenuInteraction:(UIContextMenuInteraction *)interaction configuration:(UIContextMenuConfiguration *)configuration highlightPreviewForItemWithIdentifier:(id)identifier;
- (UITargetedPreview *)contextMenuInteraction:(UIContextMenuInteraction *)interaction configuration:(UIContextMenuConfiguration *)configuration dismissalPreviewForItemWithIdentifier:(id)identifier;
@end

@protocol TsumugiMenuButton
@property (nonatomic, weak) id<TsumugiMenuDelegate> externalDelegate;
@end

@protocol TsumugiLookupResult
@property (nonatomic, readonly) NSString *provider;
@end

@protocol TsumugiShippingList
@property (nonatomic, copy, readonly) NSArray *methods;
@end

@protocol TsumugiPayment
- (void)setShippingMethods:(NSArray *)methods;
@end

@interface UIView (TsumugiContentView)
- (NSDictionary *)_autofillContext;
@end

@interface TsumugiPageGroup : NSObject
@property (nonatomic, copy) NSString *identifier;
@end

@protocol TsumugiPluginPage
- (NSString *)_groupIdentifier;
@end

@protocol TsumugiAttributedView
- (void)_setUIEventAttribution:(id)attribution;
@end

@protocol TsumugiInspectedView
- (BOOL)_isBeingInspected;
@end

@protocol TsumugiLoadedDomains
- (void)_loadedSubresourceDomainsFor:(id)view completionHandler:(void (^)(NSArray<NSString *> *domains))completion;
- (void)_clearLoadedSubresourceDomainsFor:(id)view;
@end

@interface WKHTTPCookieStore (TsumugiCookies)
- (void)_setCookieAcceptPolicy:(NSHTTPCookieAcceptPolicy)policy completionHandler:(void (^)(void))completion;
- (void)_flushCookiesToDiskWithCompletionHandler:(void (^)(void))completion;
@end

@interface NSObject (TsumugiBarcodes)
+ (NSArray<NSString *> *)supportedSymbologies;
@end

@protocol TsumugiAssertionOptions
- (instancetype)initWithKind:(NSInteger)kind relyingPartyIdentifier:(NSString *)party clientDataHash:(NSData *)hash userVerificationPreference:(NSString *)verification allowedCredentials:(NSArray *)credentials;
@end

@protocol TsumugiCreationOptions
- (void)setClientDataHash:(NSData *)hash;
@end

void TsumugiAddMissingMethods(void);
