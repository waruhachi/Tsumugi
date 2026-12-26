#import "TsumugiMissingClasses.h"

// Without a request, WebKit tells the page that signing in with a passkey isn't allowed, and the page can offer its other ways.
@implementation TsumugiPasskeyRequest

+ (instancetype)alloc {
	return nil;
}

@end

@implementation TsumugiPasskeyDescriptor

- (instancetype)initWithCredentialID:(NSData *)identifier transports:(NSArray *)transports {
	return [super init];
}

@end

@implementation TsumugiShippingMethods

- (instancetype)initWithMethods:(NSArray *)methods defaultMethod:(id)defaultMethod {
	if ((self = [super init])) {
		_methods = [methods copy];
		_defaultMethod = defaultMethod;
	}

	return self;
}

@end

// iOS 14 and 15 have some of these, but not all the methods WebKit calls, and iOS 15 ends the app when WebKit sends its request.
static Class TsumugiPasskeyClass(NSString *name) {
	if ([name isEqualToString:@"ASCPublicKeyCredentialDescriptor"]) return TsumugiPasskeyDescriptor.class;

	NSArray *requests = @[@"ASCCredentialRequestContext", @"ASCPublicKeyCredentialAssertionOptions", @"ASCPublicKeyCredentialCreationOptions", @"ASCWebAuthenticationExtensionsClientInputs"];
	return [requests containsObject:name] ? TsumugiPasskeyRequest.class : Nil;
}

// WebKit stops the app when one of these is missing. The stand-ins stay out of the runtime under Apple's names, so apps that look for a class still learn that this iOS lacks it.
Class TsumugiFindClass(const char *name) {
	Class class = name ? TsumugiPasskeyClass(@(name)) ?: objc_getClass(name) : Nil;
	if (class || !name) return class;

	static NSDictionary<NSString *, Class> *replacements;
	static NSSet<NSString *> *empty;
	static dispatch_once_t once;
	dispatch_once(&once, ^{
		replacements = @{
			@"BELayerHierarchy": TsumugiLayerHierarchy.class,
			@"BELayerHierarchyHandle": TsumugiLayerHandle.class,
			@"BELayerHierarchyHostingTransactionCoordinator": TsumugiLayerCoordinator.class,
			@"PKShippingMethods": TsumugiShippingMethods.class,
		};
		empty = [NSSet setWithArray:@[
			@"ASVInlinePreview",
			@"NSPresentationIntent",
			@"PKAutomaticReloadPaymentRequest",
			@"PKAutomaticReloadPaymentSummaryItem",
			@"PKDateComponentsRange",
			@"PKDeferredPaymentRequest",
			@"PKDeferredPaymentSummaryItem",
			@"PKPaymentOrderDetails",
			@"PKPaymentRequestCouponCodeUpdate",
			@"PKPaymentTokenContext",
			@"PKRecurringPaymentRequest",
			@"PKRecurringPaymentSummaryItem",
			@"RSABSSATokenBlinder",
			@"STDynamicActivityAttributionPublisher",
		]];
	});

	// The next two moved to other frameworks after iOS 14.
	if (!strcmp(name, "PXActivityProgressController")) {
		dlopen("/System/Library/PrivateFrameworks/PhotosUIPrivate.framework/PhotosUIPrivate", RTLD_NOW);
		return objc_getClass("PUActivityProgressController");
	}

	if (!strncmp(name, "PKPayment", 9) && strstr(name, "Controller")) {
		dlopen("/System/Library/Frameworks/PassKit.framework/PassKit", RTLD_NOW);
		return objc_getClass(name);
	}

	return replacements[@(name)] ?: [empty containsObject:@(name)] ? TsumugiMissingClass.class
																   : nil;
}

// objc_lookUpClass is too short to hook on iOS 14 and would find iOS's own WebKit classes.
Class TsumugiLookUpClass(const char *name) {
	return objc_getClass(name);
}
