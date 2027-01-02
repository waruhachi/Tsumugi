#import "TsumugiMissingMethods.h"

@implementation TsumugiPageGroup
@end

static void TsumugiAddMethod(Class class, NSString *name, const char *types, id block) {
	SEL selector = NSSelectorFromString(name);
	if (!class || class_getInstanceMethod(class, selector)) return;

	class_addMethod(class, selector, imp_implementationWithBlock(block), types);
}

// Before iOS 16 a menu asks for its preview with these, and without one it doesn't know where to open.
static void TsumugiAddPreviewMethods(Class class) {
	SEL highlight = @selector(contextMenuInteraction:configuration:highlightPreviewForItemWithIdentifier:);
	SEL dismissal = @selector(contextMenuInteraction:configuration:dismissalPreviewForItemWithIdentifier:);

	TsumugiAddMethod(class, @"contextMenuInteraction:previewForHighlightingMenuWithConfiguration:", "@@:@@", ^id(id<TsumugiMenuDelegate> object, UIContextMenuInteraction *menu, UIContextMenuConfiguration *configuration) { return [object respondsToSelector:highlight] ? [object contextMenuInteraction:menu configuration:configuration highlightPreviewForItemWithIdentifier:configuration.identifier] : nil; });
	TsumugiAddMethod(class, @"contextMenuInteraction:previewForDismissingMenuWithConfiguration:", "@@:@@", ^id(id<TsumugiMenuDelegate> object, UIContextMenuInteraction *menu, UIContextMenuConfiguration *configuration) { return [object respondsToSelector:dismissal] ? [object contextMenuInteraction:menu configuration:configuration dismissalPreviewForItemWithIdentifier:configuration.identifier] : nil; });
}

// WebKit opens the menus of form fields from a hidden button, which passes the questions on.
static void TsumugiAddButtonPreviewMethod(void) {
	Class button = TsumugiOwnClass("WKCompactContextMenuPresenterButton");
	SEL selector = @selector(contextMenuInteraction:previewForHighlightingMenuWithConfiguration:);
	SEL highlight = @selector(contextMenuInteraction:configuration:highlightPreviewForItemWithIdentifier:);

	Method method = class_getInstanceMethod(button, selector);
	if (!button || (method && method != class_getInstanceMethod(class_getSuperclass(button), selector))) return;

	id (*original)(id, SEL, id, id) = method ? (id (*)(id, SEL, id, id))method_getImplementation(method) : NULL;
	class_addMethod(button, selector, imp_implementationWithBlock(^id(id<TsumugiMenuButton> object, UIContextMenuInteraction *menu, UIContextMenuConfiguration *configuration) {
		id<TsumugiMenuDelegate> delegate = object.externalDelegate;
		if ([delegate respondsToSelector:highlight]) return [delegate contextMenuInteraction:menu configuration:configuration highlightPreviewForItemWithIdentifier:configuration.identifier];

		return original ? original(object, selector, menu, configuration) : nil;
	}), "@@:@@");
}

// Before iOS 15 the keyboard takes any answer here for a sign-in field, and then it suggests no words.
static void TsumugiShowSuggestions(void) {
	if (@available(iOS 15, *)) return;

	static BOOL done;
	Method method = done ? NULL : class_getInstanceMethod(TsumugiOwnClass("WKContentView"), @selector(_autofillContext));
	if (!method) return;

	NSDictionary *(*original)(id, SEL) = (NSDictionary * (*)(id, SEL)) method_getImplementation(method);
	method_setImplementation(method, imp_implementationWithBlock(^NSDictionary *(UIView *view) {
		NSDictionary *context = original(view, @selector(_autofillContext));
		BOOL signIn = context[@"_acceptsLoginCredentials"] && context[@"_WebViewURL"];
		return signIn || context[@"_automaticPasswordKeyboard"] ? context : nil;
	}));
	done = YES;
}

// Before iOS 15 the text assistant has no link menu of its own, so the page's view gets one.
static void TsumugiAddMenuMethods(void) {
	static const void *key = &key;
	Class assistant = objc_getClass("UITextInteractionAssistant");

	TsumugiAddMethod(assistant, @"contextMenuInteraction", "@@:", ^id(id object) { return objc_getAssociatedObject(object, key); });
	TsumugiAddMethod(assistant, @"translate:fromRect:", "v@:@{CGRect={CGPoint=dd}{CGSize=dd}}", ^(id object, NSString *text, CGRect rect){});
	TsumugiAddMethod(assistant, @"setExternalContextMenuInteractionDelegate:", "v@:@", ^(id object, UIView<UIContextMenuInteractionDelegate> *view) {
		UIContextMenuInteraction *interaction = objc_getAssociatedObject(view, key);
		if (view && !interaction) {
			TsumugiAddPreviewMethods(view.class);

			interaction = [[UIContextMenuInteraction alloc] initWithDelegate:view];
			[view addInteraction:interaction];
			objc_setAssociatedObject(view, key, interaction, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
		}

		objc_setAssociatedObject(object, key, interaction, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
	});
}

// The same names and addresses iOS 14's WebKit shows on its warning for a fraudulent website.
static void TsumugiAddWarningMethods(void) {
	Class result = objc_getClass("SSBServiceLookupResult");
	NSString *const __unsafe_unretained *name = (NSString *const __unsafe_unretained *)dlsym(RTLD_DEFAULT, "SSBProviderTencent");
	BOOL (^tencent)(id) = ^BOOL(id<TsumugiLookupResult> object) { return name && [object.provider isEqualToString:*name]; };

	TsumugiAddMethod(result, @"malwareDetailsBaseURLString", "@@:", ^id(id object) { return tencent(object) ? @"https://www.urlsec.qq.com/check.html?tpl=safari" : @"https://google.com/safebrowsing/diagnostic?tpl=safari"; });
	TsumugiAddMethod(result, @"learnMoreURL", "@@:", ^id(id object) { return [NSURL URLWithString:tencent(object) ? @"https://www.urlsec.qq.com/standard/s1.html?tpl=safari" : @"https://www.google.com/support/bin/answer.py?answer=106318"]; });
	TsumugiAddMethod(result, @"reportAnErrorBaseURLString", "@@:", ^id(id object) { return tencent(object) ? @"https://www.urlsec.qq.com/complain.html?tpl=safari" : @"https://www.google.com/safebrowsing/report_error/?tpl=safari"; });
	TsumugiAddMethod(result, @"localizedProviderDisplayName", "@@:", ^id(id object) { return tencent(object) ? @"Tencent Safe Browsing" : @"Google Safe Browsing"; });
}

// Before iOS 16 a group in the bar above the keyboard is hidden by taking its buttons out.
static void TsumugiAddButtonGroupMethods(void) {
	static const void *key = &key;

	TsumugiAddMethod(UIBarButtonItemGroup.class, @"isHidden", "B@:", ^BOOL(id group) { return objc_getAssociatedObject(group, key) != nil; });
	TsumugiAddMethod(UIBarButtonItemGroup.class, @"setHidden:", "v@:B", ^(UIBarButtonItemGroup *group, BOOL hidden) {
		NSArray<UIBarButtonItem *> *items = objc_getAssociatedObject(group, key);
		if (hidden == (items != nil)) return;

		objc_setAssociatedObject(group, key, hidden ? group.barButtonItems : nil, OBJC_ASSOCIATION_COPY_NONATOMIC);
		group.barButtonItems = hidden ? @[] : items;
	});
}

// Safari asks WebKit itself for these, and newer versions renamed or moved them.
static void TsumugiAddSafariMethods(void) {
	Class page = TsumugiOwnClass("WKWebProcessPlugInBrowserContextController");

	TsumugiAddMethod(page, @"pageGroup", "@@:", ^id(id<TsumugiPluginPage> object) {
		TsumugiPageGroup *group = [TsumugiPageGroup new];
		group.identifier = [object _groupIdentifier];
		return group;
	});

	TsumugiAddMethod(TsumugiOwnClass("WKWebView"), @"_setEventAttribution:", "v@:@", ^(id<TsumugiAttributedView> view, id attribution) { [view _setUIEventAttribution:attribution]; });
	TsumugiAddMethod(TsumugiOwnClass("WKWebView"), @"_hasInspectorFrontend", "B@:", ^BOOL(id<TsumugiInspectedView> view) { return [view _isBeingInspected]; });

	Class store = TsumugiOwnClass("WKWebsiteDataStore");
	TsumugiAddMethod(store, @"_loadedThirdPartyDomainsFor:completionHandler:", "v@:@@?", ^(id<TsumugiLoadedDomains> object, id view, void (^completion)(NSArray<NSString *> *)) { [object _loadedSubresourceDomainsFor:view completionHandler:completion]; });
	TsumugiAddMethod(store, @"_clearLoadedThirdPartyDomainsFor:", "v@:@", ^(id<TsumugiLoadedDomains> object, id view) { [object _clearLoadedSubresourceDomainsFor:view]; });

	// The first versions of iOS 14 ask the process pool about cookies, and Safari does it at launch.
	Class pool = TsumugiOwnClass("WKProcessPool");
	TsumugiAddMethod(pool, @"_setCookieAcceptPolicy:", "v@:Q", ^(id object, NSHTTPCookieAcceptPolicy policy) { [[[store defaultDataStore] httpCookieStore] _setCookieAcceptPolicy:policy completionHandler:^{}]; });
	TsumugiAddMethod(pool, @"_syncNetworkProcessCookies", "v@:", ^(id object) { [[[store defaultDataStore] httpCookieStore] _flushCookiesToDiskWithCompletionHandler:^{}]; });
	TsumugiAddMethod(TsumugiOwnClass("_WKProcessPoolConfiguration"), @"setHSTSStorageDirectory:", "v@:@", ^(id object, NSURL *directory){});
}

// WebKit asks for these without a check, and they only came with iOS 14.5.
static void TsumugiAddErrorAndKeyMethods(void) {
	TsumugiAddMethod(NSError.class, @"underlyingErrors", "@@:", ^NSArray *(NSError *error) {
		NSError *underlying = error.userInfo[NSUnderlyingErrorKey];
		return underlying ? @[underlying] : @[];
	});

	// WebKit only reads the identifier of what it gets here, and the request has the same one.
	Class request = objc_getClass("AVContentKeyRequest");
	TsumugiAddMethod(request, @"contentKeySpecifier", "@@:", ^id(id object) { return object; });
	TsumugiAddMethod(request, @"contentKey", "@@:", ^id(id object) { return nil; });
}

// For a protected video, WebKit asks for this kind of session without a check, and it only came with iOS 16.1. The usual kind takes its place.
static void TsumugiAddKeySessionMethod(void) {
	TsumugiAddMethod(object_getClass(objc_getClass("AVContentKeySession")), @"contentKeySessionWithLegacyWebKitCompatibilityModeAndKeySystem:storageDirectoryAtURL:", "@@:@@", ^id(Class session, AVContentKeySystem system, NSURL *storage) {
		return storage ? [session contentKeySessionWithKeySystem:system storageDirectoryAtURL:storage] : [session contentKeySessionWithKeySystem:system];
	});
}

// Newer kinds of payment that a page can offer. Without them the sheet shows the plain total.
static void TsumugiAddPaymentMethods(void) {
	for (NSString *name in @[@"PKPaymentRequest", @"PKPaymentRequestUpdate", @"PKPaymentAuthorizationResult"]) {
		Class class = objc_getClass(name.UTF8String);
		for (NSString *setter in @[@"setAutomaticReloadPaymentRequest:", @"setCouponCode:", @"setDeferredPaymentRequest:", @"setMultiTokenContexts:", @"setOrderDetails:", @"setRecurringPaymentRequest:", @"setUserAgent:"])
			TsumugiAddMethod(class, setter, "v@:@", ^(id object, id value){});

		for (NSString *setter in @[@"setApplePayLaterAvailability:", @"setShippingContactEditingMode:"]) TsumugiAddMethod(class, setter, "v@:q", ^(id object, NSInteger value){});
		TsumugiAddMethod(class, @"setSupportsCouponCode:", "v@:B", ^(id object, BOOL value){});
		TsumugiAddMethod(class, @"setAvailableShippingMethods:", "v@:@", ^(id<TsumugiPayment> payment, id<TsumugiShippingList> list) { [payment setShippingMethods:list.methods]; });
	}
}

static NSData *TsumugiHash(NSData *data) {
	if (!data) return nil;

	NSMutableData *hash = [NSMutableData dataWithLength:CC_SHA256_DIGEST_LENGTH];
	CC_SHA256(data.bytes, (CC_LONG)data.length, hash.mutableBytes);

	return hash;
}

// From iOS 17.4 a passkey request takes the client data itself. Before that it takes the hash.
static void TsumugiAddPasskeyMethods(void) {
	TsumugiAddMethod(objc_getClass("ASCPublicKeyCredentialAssertionOptions"), @"initWithKind:relyingPartyIdentifier:clientDataJSON:userVerificationPreference:allowedCredentials:", "@@:q@@@@", ^id(id<TsumugiAssertionOptions> options, NSInteger kind, NSString *party, NSData *clientData, NSString *verification, NSArray *credentials) {
		return [options initWithKind:kind relyingPartyIdentifier:party clientDataHash:TsumugiHash(clientData) userVerificationPreference:verification allowedCredentials:credentials];
	});
	TsumugiAddMethod(objc_getClass("ASCPublicKeyCredentialCreationOptions"), @"setClientDataJSON:", "v@:@", ^(id<TsumugiCreationOptions> options, NSData *clientData) {
		[options setClientDataHash:TsumugiHash(clientData)];
	});
}

// For a print preview on the main thread, WebKit waits for the wrong answer and never stops. Only iOS 14 and 15 draw there. Drawing from a PDF waits for the right one.
static void TsumugiPrintFromPDF(void) {
	if (@available(iOS 16, *)) return;

	static BOOL done;
	Method method = done ? NULL : class_getInstanceMethod(TsumugiOwnClass("_WKWebViewPrintFormatter"), NSSelectorFromString(@"_shouldDrawUsingBitmap"));
	if (!method) return;

	method_setImplementation(method, imp_implementationWithBlock(^BOOL(id formatter) { return NO; }));
	done = YES;
}

// WebKit asks the system for time to finish saving. Before iOS 16 the name it uses for that is unknown, so the older one takes its place.
static void TsumugiFinishSaving(void) {
	if (@available(iOS 16, *)) return;

	static BOOL done;
	SEL selector = NSSelectorFromString(@"attributeWithDomain:name:");
	Method method = done ? NULL : class_getClassMethod(objc_getClass("RBSDomainAttribute"), selector);
	if (!method) return;

	id (*original)(Class, SEL, NSString *, NSString *) = (id (*)(Class, SEL, NSString *, NSString *))method_getImplementation(method);
	method_setImplementation(method, imp_implementationWithBlock(^id(Class class, NSString *domain, NSString *name) {
		return original(class, selector, domain, [name isEqualToString:@"FinishTaskCanSleep"] ? @"FinishTaskInterruptable" : name);
	}));
	done = YES;
}

// Called again after each framework WebKit opens, because some of these classes load late.
void TsumugiAddMissingMethods(void) {
	id integerSetter = ^(id object, NSInteger value) {};
	id flagSetter = ^(id object, BOOL value) {};
	id objectSetter = ^(id object, id value) {};

	Class traits = objc_getClass("UITextInputTraits");
	TsumugiAddMethod(traits, @"setInlinePredictionType:", "v@:q", integerSetter);
	TsumugiAddMethod(traits, @"inlinePredictionType", "q@:", ^NSInteger(id object) { return 0; });

	// WebKit only shows a video that a page feeds in pieces if this exists. Without a frame, copying such a video to a canvas gives nothing.
	TsumugiAddMethod(objc_getClass("AVSampleBufferDisplayLayer"), @"copyDisplayedPixelBuffer", "^{__CVBuffer=}@:", ^CVPixelBufferRef(id object) { return NULL; });

	TsumugiAddMethod(NSURLRequest.class, @"_useEnhancedPrivacyMode", "B@:", ^BOOL(id object) { return NO; });
	TsumugiAddMethod(NSMutableURLRequest.class, @"_setUseEnhancedPrivacyMode:", "v@:B", flagSetter);

	TsumugiAddMethod(NSURLSessionConfiguration.class, @"setProxyConfigurations:", "v@:@", objectSetter);
	TsumugiAddMethod(NSURLSessionConfiguration.class, @"proxyConfigurations", "@@:", ^id(id object) { return @[]; });

	TsumugiAddMethod(object_getClass(NSURL.class), @"URLWithString:encodingInvalidCharacters:", "@@:@B", ^id(id object, NSString *string, BOOL encode) { return string ? [NSURL URLWithString:string] : nil; });

	TsumugiAddMethod(UIScrollView.class, @"allowsKeyboardScrolling", "B@:", ^BOOL(id object) { return YES; });
	TsumugiAddMethod(UIScrollView.class, @"setAllowsKeyboardScrolling:", "v@:B", flagSetter);
	TsumugiAddMethod(UIScrollView.class, @"isScrollAnimating", "B@:", ^BOOL(id object) { return NO; });
	TsumugiAddMethod(UIScrollView.class, @"stopScrollingAndZooming", "v@:", ^(UIScrollView *scrollView) { [scrollView setContentOffset:scrollView.contentOffset animated:NO]; });
	TsumugiAddMethod(UIScrollView.class, @"showScrollIndicatorsForContentOffsetChanges:", "v@:@?", ^(id object, void (^changes)(void)) { if (changes) changes(); });

	for (NSString *setter in @[@"_setAllowsParentToBeginHorizontally:", @"_setAllowsParentToBeginVertically:"]) TsumugiAddMethod(UIScrollView.class, setter, "v@:B", flagSetter);

	TsumugiAddMethod(object_getClass(objc_getClass("PDFHostViewController")), @"setUseIOSurfaceForTiles:", "v@:B", flagSetter);
	TsumugiAddMethod(objc_getClass("ASCCredentialRequestContext"), @"setWindowSceneIdentifier:", "v@:@", objectSetter);
	TsumugiAddPasskeyMethods();
	TsumugiPrintFromPDF();
	TsumugiFinishSaving();

	TsumugiAddMethod(NSURLRequest.class, @"attribution", "Q@:", ^NSUInteger(id object) { return 0; });
	TsumugiAddMethod(NSMutableURLRequest.class, @"setAttribution:", "v@:Q", ^(id object, NSUInteger attribution){});
	TsumugiAddMethod(NSURLRequest.class, @"_privacyProxyFailClosedForUnreachableNonMainHosts", "B@:", ^BOOL(id object) { return NO; });
	TsumugiAddMethod(NSMutableURLRequest.class, @"_setPrivacyProxyFailClosedForUnreachableNonMainHosts:", "v@:B", flagSetter);

	// Before iOS 15 there is no private relay, so no connection is ever eligible for it.
	TsumugiAddMethod(NSURLSessionTaskTransactionMetrics.class, @"_privacyStance", "i@:", ^int(id object) { return 1; });

	TsumugiAddMethod(NSURLRequest.class, @"_needsNetworkTrackingPrevention", "B@:", ^BOOL(id object) { return NO; });
	TsumugiAddMethod(NSMutableURLRequest.class, @"_setNeedsNetworkTrackingPrevention:", "v@:B", flagSetter);
	TsumugiAddMethod(NSMutableURLRequest.class, @"_setProhibitPrivacyProxy:", "v@:B", flagSetter);
	TsumugiAddMethod(NSURLSessionTaskTransactionMetrics.class, @"_isUnlistedTracker", "B@:", ^BOOL(id object) { return NO; });

	for (Class class in @[CAAnimation.class, CADisplayLink.class]) {
		TsumugiAddMethod(class, @"setPreferredFrameRateRange:", "v@:{CAFrameRateRange=fff}", ^(id object, TsumugiFrameRateRange range){});
		TsumugiAddMethod(class, @"setHighFrameRateReason:", "v@:I", ^(id object, uint32_t reason){});
	}

	TsumugiAddMethod(UIWindowScene.class, @"_enhancedWindowingEnabled", "B@:", ^BOOL(id object) { return NO; });
	TsumugiAddMethod(UIWindowScene.class, @"_isInLiveResize", "B@:", ^BOOL(id object) { return NO; });
	TsumugiAddMethod(object_getClass(objc_getClass("UIKeyboard")), @"usesInputSystemUI", "B@:", ^BOOL(id object) { return NO; });
	TsumugiAddMethod(object_getClass(UIPointerStyle.class), @"systemPointerStyle", "@@:", ^id(id object) { return nil; });
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
	TsumugiAddMethod(UIViewController.class, @"setNeedsUpdateOfSupportedInterfaceOrientations", "v@:", ^(id object) { [UIViewController attemptRotationToDeviceOrientation]; });
#pragma clang diagnostic pop
	TsumugiAddMethod(UIViewController.class, @"activePresentationController", "@@:", ^id(UIViewController *controller) { return controller.presentingViewController ? controller.presentationController : nil; });

	TsumugiAddMethod(UIResponder.class, @"_dataOwnerForCopy", "q@:", ^NSInteger(id object) { return 0; });
	TsumugiAddMethod(UIResponder.class, @"_dataOwnerForPaste", "q@:", ^NSInteger(id object) { return 0; });
	TsumugiAddMethod(object_getClass(UIPasteboard.class), @"_performAsDataOwner:block:", "v@:q@?", ^(id object, NSInteger owner, void (^block)(void)) { block(); });

	TsumugiAddMethod(objc_getClass("PHPickerConfiguration"), @"_setAllowsDownscaling:", "v@:B", flagSetter);
	TsumugiAddMethod(objc_getClass("LPLinkMetadata"), @"_setIncomplete:", "v@:B", flagSetter);
	TsumugiAddMethod(objc_getClass("CLLocationManager"), @"initWithWebsiteIdentifier:", "@@:@", ^id(id object, NSString *identifier) { return [object init]; });
	TsumugiAddMethod(objc_getClass("CoreTelephonyClient"), @"isAutofilleSIMIdAllowedForDomain:error:", "B@:@^@", ^BOOL(id object, NSString *domain, NSError **error) { return NO; });
	TsumugiAddMethod(objc_getClass("AVAudioSession"), @"setHostProcessAttribution:error:", "B@:@^@", ^BOOL(id object, NSArray *processes, NSError **error) { return YES; });

	// The answer for a camera that doesn't know its distance.
	TsumugiAddMethod(objc_getClass("AVCaptureDevice"), @"minimumFocusDistance", "q@:", ^NSInteger(id object) { return -1; });
	TsumugiAddMethod(objc_getClass("AVPlayerController"), @"setExternalPlaybackAirPlayDeviceLocalizedName:", "v@:@", objectSetter);

	// WebKit only counts these to recognize a stream.
	TsumugiAddMethod(objc_getClass("AVURLAsset"), @"variants", "@@:", ^id(AVURLAsset *asset) { return [asset.URL.pathExtension.lowercaseString isEqualToString:@"m3u8"] ? @[NSNull.null] : @[]; });

	TsumugiAddMethod(objc_getClass("VNRequest"), @"supportedComputeStageDevicesAndReturnError:", "@@:^@", ^id(id object, NSError **error) { return nil; });
	TsumugiAddMethod(objc_getClass("VNDetectBarcodesRequest"), @"supportedSymbologiesAndReturnError:", "@@:^@", ^id(id object, NSError **error) { return [[object class] supportedSymbologies]; });

	// Without an answer the web process waits five seconds for this database before its first page.
	TsumugiAddMethod(objc_getClass("LSDatabaseContext"), @"getSystemContentDatabaseObject4WebKit:", "v@:@?", ^(id<TsumugiDatabaseContext> context, void (^completion)(xpc_object_t database, NSError *error)) {
		id observer = [context addDatabaseChangeObserver4WebKit:^(xpc_object_t database) { completion(database, nil); }];
		[context removeDatabaseChangeObserver4WebKit:observer];
	});

	TsumugiAddMenuMethods();
	TsumugiShowSuggestions();
	TsumugiAddButtonGroupMethods();
	TsumugiAddSafariMethods();
	TsumugiAddErrorAndKeyMethods();
	TsumugiAddKeySessionMethod();
	TsumugiAddButtonPreviewMethod();
	TsumugiAddPreviewMethods(TsumugiOwnClass("WKActionSheetAssistant"));
	TsumugiAddWarningMethods();
	TsumugiAddPaymentMethods();
	TsumugiAddMethod(objc_getClass("PKShippingMethod"), @"dateComponentsRange", "@@:", ^id(id object) { return nil; });
	TsumugiAddMethod(objc_getClass("PKShippingMethod"), @"setDateComponentsRange:", "v@:@", objectSetter);

	// iOS 16 has no early check. Its credential agent decides when a passkey is asked for.
	TsumugiAddMethod(object_getClass(objc_getClass("ASCWebKitSPISupport")), @"getCanCurrentProcessAccessPasskeysForRelyingParty:withCompletionHandler:", "v@:@@?", ^(id object, NSString *party, void (^completion)(BOOL)) { completion(YES); });
}

__attribute__((constructor)) static void TsumugiMissingMethodsStart(void) {
	TsumugiAddMissingMethods();
}

#if DEBUG
// Lets a test run go on past a method this iOS doesn't have, and lists it. The call returns zero.
static NSMethodSignature *(*TsumugiSignature[2])(id object, SEL selector, SEL message);
static void (*TsumugiForwardInvocation[2])(id object, SEL selector, NSInvocation *invocation);

static void TsumugiMissingInvocation(id object, SEL selector, NSInvocation *invocation);

static NSMethodSignature *TsumugiMissingSignature(id object, SEL selector, SEL message) {
	NSMethodSignature *signature = TsumugiSignature[object_isClass(object)](object, selector, message);
	BOOL forwards = class_getMethodImplementation(object_getClass(object), @selector(forwardInvocation:)) != (IMP)TsumugiMissingInvocation;
	if (signature || forwards || [NSStringFromSelector(message) hasPrefix:@"cf_"]) return signature;

	const char *caller = NULL;
	Dl_info info;
	for (NSNumber *address in [NSThread.callStackReturnAddresses subarrayWithRange:NSMakeRange(0, MIN(NSThread.callStackReturnAddresses.count, 8u))])
		if (dladdr((void *)address.unsignedLongValue, &info) && strstr(info.dli_fname, "/Tsumugi")) caller = strrchr(info.dli_fname, '/') + 1;

	fprintf(stderr, "MISSING %c[%s %s] from %s\n", object_isClass(object) ? '+' : '-', object_getClassName(object), sel_getName(message), caller ?: "elsewhere");
	fflush(stderr);
	return [NSMethodSignature signatureWithObjCTypes:"@@:"];
}

static void TsumugiMissingInvocation(id object, SEL selector, NSInvocation *invocation) {
	if ([object respondsToSelector:invocation.selector]) {
		TsumugiForwardInvocation[object_isClass(object)](object, selector, invocation);
		return;
	}

	void *zero = NULL;
	[invocation setReturnValue:&zero];
}

__attribute__((constructor)) static void TsumugiMissingListStart(void) {
	for (Class class in @[NSObject.class, object_getClass(NSObject.class)]) {
		Method signature = class_getInstanceMethod(class, @selector(methodSignatureForSelector:));
		Method forward = class_getInstanceMethod(class, @selector(forwardInvocation:));
		TsumugiSignature[class != NSObject.class] = (void *)method_getImplementation(signature);
		TsumugiForwardInvocation[class != NSObject.class] = (void *)method_getImplementation(forward);
		class_replaceMethod(class, @selector(methodSignatureForSelector:), (IMP)TsumugiMissingSignature, method_getTypeEncoding(signature));
		class_replaceMethod(class, @selector(forwardInvocation:), (IMP)TsumugiMissingInvocation, method_getTypeEncoding(forward));
	}
}
#endif
