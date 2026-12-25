#import "TsumugiMissingClasses.h"

@implementation TsumugiCredentialAgent

// A refusal lets the page offer its other ways to sign in.
- (void)performAuthorizationRequestsForContext:(id)context withCompletionHandler:(void (^)(id credential, NSError *error))completion {
	completion(nil, [NSError errorWithDomain:NSCocoaErrorDomain code:NSFeatureUnsupportedError userInfo:nil]);
}

- (void)performSilentAuthorizationRequestsForContext:(id)context withCompletionHandler:(void (^)(id credential, NSError *error))completion {
	[self performAuthorizationRequestsForContext:context withCompletionHandler:completion];
}

- (void)cancelCurrentRequest {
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

// WebKit stops the app when one of these is missing. The stand-ins stay out of the runtime under Apple's names, so apps that look for a class still learn that this iOS lacks it.
Class TsumugiFindClass(const char *name) {
	Class class = objc_getClass(name);
	if (class || !name) return class;

	static NSDictionary<NSString *, Class> *replacements;
	static NSSet<NSString *> *empty;
	static dispatch_once_t once;
	dispatch_once(&once, ^{
		replacements = @{
			@"ASCAgentProxy": TsumugiCredentialAgent.class,
			@"BELayerHierarchy": TsumugiLayerHierarchy.class,
			@"BELayerHierarchyHandle": TsumugiLayerHandle.class,
			@"BELayerHierarchyHostingTransactionCoordinator": TsumugiLayerCoordinator.class,
			@"PKShippingMethods": TsumugiShippingMethods.class,
		};
		empty = [NSSet setWithArray:@[
			@"ASCPlatformPublicKeyCredentialAssertion",
			@"ASCPlatformPublicKeyCredentialRegistration",
			@"ASCPublicKeyCredentialAssertionOptions",
			@"ASCPublicKeyCredentialCreationOptions",
			@"ASCPublicKeyCredentialDescriptor",
			@"ASCSecurityKeyPublicKeyCredentialAssertion",
			@"ASCSecurityKeyPublicKeyCredentialRegistration",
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
