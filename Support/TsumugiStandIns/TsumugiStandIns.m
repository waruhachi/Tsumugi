#import "TsumugiStandIns.h"

const CGFloat kCTFontWidthUltraCompressed = -0.5;
const CGFloat kCTFontWidthExtraCompressed = -0.4;
const CGFloat kCTFontWidthExtraExpanded = 0.3;

const CFStringRef kCGGradientInterpolatesPremultiplied = CFSTR("kCGGradientInterpolatesPremultiplied");

// iOS 14's encoder doesn't know the constrained profile, and every baseline decoder accepts plain baseline.
const CFStringRef kVTProfileLevel_H264_ConstrainedBaseline_AutoLevel = CFSTR("H264_Baseline_AutoLevel");

// This key, the identity token and event attributions only came with iOS 14.5. Without stand-ins, WebKit can't be loaded before that.
const CFStringRef TsumugiBaseLayerFrameRate = CFSTR("BaseLayerFrameRateFraction");

CFStringRef TsumugiExtendedDisplayP3 = CFSTR("kCGColorSpaceExtendedDisplayP3");
CFStringRef TsumugiExtendedBT2020 = CFSTR("kCGColorSpaceExtendedITUR_2020");

const UIActivityType UIActivityTypeSharePlay = @"com.apple.UIKit.activity.SharePlay";
NSNotificationName const _UIWindowSceneDidEndLiveResizeNotification = @"_UIWindowSceneDidEndLiveResizeNotification";
NSNotificationName const _UIWindowSceneEnhancedWindowingModeChanged = @"_UIWindowSceneEnhancedWindowingModeChanged";

// iOS 14.0 doesn't know these two color spaces. The usual ones are the same, only without colors outside their range.
__attribute__((constructor)) static void TsumugiChooseColorSpaces(void) {
	if (@available(iOS 14.1, *)) return;

	TsumugiExtendedDisplayP3 = kCGColorSpaceDisplayP3;
	TsumugiExtendedBT2020 = kCGColorSpaceITUR_2020;
}

#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wmissing-prototypes"

CAFrameRateRange CAFrameRateRangeMake(float minimum, float maximum, float preferred) {
	return (CAFrameRateRange){minimum, maximum, preferred};
}

void CGEnterLockdownModeForPDF(void) {
}

// iOS 14 always blends the plain colors. Where the opacity changes, extra stops along the way give the premultiplied blend.
CGGradientRef CGGradientCreateWithColorComponentsAndOptions(CGColorSpaceRef space, const CGFloat *components, const CGFloat *locations, size_t count, CFDictionaryRef options) {
	bool premultiplied = options && CFDictionaryGetValue(options, kCGGradientInterpolatesPremultiplied) == kCFBooleanTrue;
	if (!premultiplied || !locations || count < 2 || CGColorSpaceGetNumberOfComponents(space) != 3) return CGGradientCreateWithColorComponents(space, components, locations, count);

	enum { steps = 16 };

	CGFloat *moreComponents = malloc(count * steps * 4 * sizeof(CGFloat));
	CGFloat *moreLocations = malloc(count * steps * sizeof(CGFloat));
	size_t total = 0;

	for (size_t stop = 0; stop < count; stop++) {
		const CGFloat *from = components + stop * 4, *to = from + 4;
		bool blend = stop + 1 < count && from[3] != to[3] && locations[stop + 1] > locations[stop];

		for (int step = 0; step < (blend ? steps : 1); step++) {
			CGFloat part = (CGFloat)step / steps;
			// A fully clear stop takes its neighbor's color.
			if (blend && !step && !from[3]) part = 1e-6;
			CGFloat alpha = blend ? from[3] + (to[3] - from[3]) * part : from[3];
			CGFloat *color = moreComponents + total * 4;

			for (int channel = 0; channel < 3; channel++)
				color[channel] = blend && alpha ? (from[channel] * from[3] * (1 - part) + to[channel] * to[3] * part) / alpha : from[channel];
			color[3] = alpha;
			moreLocations[total++] = blend ? locations[stop] + (locations[stop + 1] - locations[stop]) * part : locations[stop];
		}

		if (blend && !to[3]) {
			CGFloat *color = moreComponents + total * 4;
			memcpy(color, from, 3 * sizeof(CGFloat));
			color[3] = 0;
			moreLocations[total++] = locations[stop + 1];
		}
	}

	CGGradientRef gradient = CGGradientCreateWithColorComponents(space, moreComponents, moreLocations, total);
	free(moreComponents);
	free(moreLocations);
	return gradient;
}

CFArrayRef CTFontCopyVariationAxesInternal(CTFontRef font) {
	return CTFontCopyVariationAxes(font);
}

CFTypeRef CVBufferCopyAttachment(CVBufferRef buffer, CFStringRef key, CVAttachmentMode *mode) {
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
	CFTypeRef attachment = CVBufferGetAttachment(buffer, key, mode);
	return attachment ? CFRetain(attachment) : NULL;
}

kern_return_t IOSurfaceSetOwnershipIdentity(IOSurfaceRef surface, task_id_token_t identity, int ledger, uint32_t options) {
	return KERN_SUCCESS;
}

OSStatus SecTrustSetClientAuditToken(SecTrustRef trust, CFDataRef token) {
	return errSecSuccess;
}

CFArrayRef SecTrustCopyCertificateChain(SecTrustRef trust) {
	NSMutableArray *chain = [NSMutableArray array];
	for (CFIndex index = 0; index < SecTrustGetCertificateCount(trust); index++) [chain addObject:(__bridge id)SecTrustGetCertificateAtIndex(trust, index)];

	return CFBridgingRetain(chain);
}

void _CFURLStorageSessionDisableCache(CFTypeRef session) {
}

const struct mach_header *_dyld_get_dlopen_image_header(void *handle) {
	return NULL;
}

char *xpc_connection_copy_invalidation_reason(xpc_connection_t connection) {
	return NULL;
}

int64_t sandbox_enable_state_flag(const char *flag, audit_token_t token) {
	return 0;
}

const char *nw_endpoint_get_known_tracker_name(void *endpoint) {
	return NULL;
}

void nw_parameters_set_is_known_tracker(void *parameters, bool tracker) {
}

void nw_parameters_set_is_third_party_web_content(void *parameters, bool thirdParty) {
}

xpc_object_t nw_proxy_config_copy_agent_data(void *configuration) {
	return NULL;
}

void nw_proxy_config_get_identifier(void *configuration, uuid_t identifier) {
	uuid_clear(identifier);
}

#pragma clang diagnostic pop

// iOS 14 keeps this in a separate Swift library. A Swift string comes back in two registers, like this structure.
TsumugiSwiftString TsumugiBridgeString(NSString *string) {
	static TsumugiSwiftString (*bridge)(NSString *string);
	static dispatch_once_t once;
	dispatch_once(&once, ^{
		bridge = dlsym(dlopen("/usr/lib/swift/libswiftFoundation.dylib", RTLD_LAZY), "$sSS10FoundationE36_unconditionallyBridgeFromObjectiveCySSSo8NSStringCSgFZ");
	});

	return bridge(string);
}

// CoreText reads every web font format itself here, so WebKit can have back the file it just opened. These fonts are plain C++ objects, not Objective-C ones.
static _Thread_local CFArrayRef TsumugiLastFonts;
static _Thread_local CFDataRef TsumugiLastFontData;

CFArrayRef TsumugiFontsFromData(CFDataRef data) {
	CFArrayRef fonts = FPFontCreateFontsFromData(data);
	if (TsumugiLastFonts) CFRelease(TsumugiLastFonts);
	if (TsumugiLastFontData) CFRelease(TsumugiLastFontData);
	TsumugiLastFonts = fonts ? CFRetain(fonts) : NULL;
	TsumugiLastFontData = fonts ? CFRetain(data) : NULL;

	return fonts;
}

CFDataRef FPFontCopySFNTData(const void *font) {
	for (CFIndex index = 0; TsumugiLastFonts && index < CFArrayGetCount(TsumugiLastFonts); index++)
		if (CFArrayGetValueAtIndex(TsumugiLastFonts, index) == font) return CFRetain(TsumugiLastFontData);

	return NULL;
}

// iOS 14's web process isn't allowed to count a port's rights, only to ask which kinds it holds.
kern_return_t TsumugiPortReferences(ipc_space_t task, mach_port_name_t name, mach_port_right_t right, mach_port_urefs_t *count) {
	kern_return_t result = mach_port_get_refs(task, name, right, count);
	if (result != KERN_DENIED) return result;

	mach_port_type_t type = 0;
	result = mach_port_type(task, name, &type);
	*count = !result && type & MACH_PORT_TYPE(right) ? 1 : 0;
	return result;
}

// WebKit only uses the token to have memory counted for the right process, and goes on without one.
kern_return_t TsumugiCreateIdentityToken(task_t task, mach_port_t *token) {
	static kern_return_t (*create)(task_t task, mach_port_t *token);
	static dispatch_once_t once;
	dispatch_once(&once, ^{ create = dlsym(RTLD_DEFAULT, "task_create_identity_token"); });

	return create ? create(task, token) : KERN_NOT_SUPPORTED;
}

@implementation TsumugiEventAttribution

+ (instancetype)alloc {
	return [objc_getClass("UIEventAttribution") alloc];
}

@end
