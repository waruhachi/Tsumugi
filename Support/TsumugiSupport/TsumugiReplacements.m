#import "TsumugiReplacements.h"

const CFStringRef TsumugiAttributeSharingGroup = CFSTR("ggrp");

// UIKit only has this name since iOS 16.1, and without it WebKit can't be loaded. Newer versions post the same text.
NSNotificationName const TsumugiEndLiveResizeNotification = @"UIWindowSceneDidEndLiveResizeNotification";

NSString *const TsumugiContentTypeCellularEID = @"cellular-eid";
NSString *const TsumugiContentTypeCellularIMEI = @"cellular-imei";

OSStatus TsumugiImageDecodingOption(void) {
	return noErr;
}

void *TsumugiMissingObject(void) {
	return NULL;
}

@implementation TsumugiInstallAttributionService

+ (instancetype)sharedInstance {
	static TsumugiInstallAttributionService *service;
	static dispatch_once_t once;
	dispatch_once(&once, ^{
		service = [self new];
	});

	return service;
}

- (void)addInstallWebAttributionParamsWithConfig:(id)configuration completionHandler:(void (^)(NSError *))completionHandler {
	if (completionHandler) completionHandler([NSError errorWithDomain:NSCocoaErrorDomain code:NSFeatureUnsupportedError userInfo:nil]);
}

@end

@implementation TsumugiVisibilityPropagationView

- (instancetype)initWithFrame:(CGRect)frame pid:(pid_t)processIdentifier environmentIdentifier:(NSString *)environmentIdentifier {
	return (TsumugiVisibilityPropagationView *)TsumugiCreateVisibilityView(processIdentifier, environmentIdentifier) ?: [self initWithFrame:frame];
}

@end

@implementation TsumugiMissingClass

+ (instancetype)allocWithZone:(struct _NSZone *)zone {
	return nil;
}

+ (BOOL)resolveClassMethod:(SEL)selector {
	return class_addMethod(object_getClass(self), selector, (IMP)TsumugiMissingObject, "@@:");
}

@end

@implementation TsumugiHelperProcess {
	NSString *_service;
	xpc_connection_t _connection;
}

+ (void)startService:(NSString *)service completion:(void (^)(TsumugiHelperProcess *process, NSError *error))completion {
	TsumugiHelperProcess *process = [self new];
	process->_service = [service copy];

	completion(process, nil);
}

+ (void)webContentProcessWithBundleID:(NSString *)service interruptionHandler:(void (^)(void))interruptionHandler completion:(void (^)(TsumugiHelperProcess *process, NSError *error))completion {
	[self startService:service completion:completion];
}

+ (void)networkProcessWithBundleID:(NSString *)service interruptionHandler:(void (^)(void))interruptionHandler completion:(void (^)(TsumugiHelperProcess *process, NSError *error))completion {
	[self startService:service completion:completion];
}

+ (void)renderingProcessWithBundleID:(NSString *)service interruptionHandler:(void (^)(void))interruptionHandler completion:(void (^)(TsumugiHelperProcess *process, NSError *error))completion {
	[self startService:service completion:completion];
}

- (xpc_connection_t)makeLibXPCConnectionError:(NSError **)error {
	_connection = TsumugiCreateHelperConnection(_service);

	return _connection;
}

- (id)grantCapability:(id)capability error:(NSError **)error {
	return nil;
}

- (id)grantCapability:(id)capability error:(NSError **)error invalidationHandler:(void (^)(void))invalidationHandler {
	return nil;
}

- (id<UIInteraction>)createVisibilityPropagationInteraction {
	return _connection ? [[TsumugiVisibilityInteraction alloc] initWithConnection:_connection] : nil;
}

- (void)invalidate {
}

@end

@implementation TsumugiScrollView

@synthesize transfersHorizontalScrollingToParent = _transfersHorizontalScrollingToParent;
@synthesize transfersVerticalScrollingToParent = _transfersVerticalScrollingToParent;

@end

@implementation TsumugiTextSuggestion

- (instancetype)initWithInputText:(NSString *)inputText {
	self = [super init];
	if (self) _inputText = [inputText copy];

	return self;
}

@end
