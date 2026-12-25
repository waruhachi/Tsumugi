#import "TsumugiPictures.h"

// Page processes can only decode HEIC and AVIF pictures after VideoToolbox is told to work inside the process. Otherwise they come out black.
// Once told, it can't be undone and H.264 calls stop working. So it's told at the first such picture, never after an H.264 call has started, and later calls use VP8 or VP9.
static _Atomic bool TsumugiCallStarted;

static void TsumugiStopOfferingH264(void) {
	for (NSString *name in @[@"WK_RTCDefaultVideoDecoderFactory", @"WK_RTCDefaultVideoEncoderFactory"]) {
		SEL selector = NSSelectorFromString(@"supportedCodecs");
		Method method = class_getInstanceMethod(TsumugiImageClass("TsumugiWebRTC.dylib", name.UTF8String), selector);
		if (!method) continue;

		NSArray *(*original)(id, SEL) = (NSArray * (*)(id, SEL)) method_getImplementation(method);
		method_setImplementation(method, imp_implementationWithBlock(^NSArray *(id factory) {
			return [original(factory, selector) filteredArrayUsingPredicate:[NSPredicate predicateWithBlock:^BOOL(id<TsumugiCallFormat> format, NSDictionary *bindings) { return ![[format name] isEqualToString:@"H264"]; }]];
		}));
	}
}

static void TsumugiDecodePicturesHere(void) {
	enum { TsumugiAllRestrictions = 15 };

	static const CMVideoCodecType allowed[] = {kCMVideoCodecType_HEVC, kCMVideoCodecType_HEVCWithAlpha, kCMVideoCodecType_AV1};

	void *image = dlopen("/System/Library/Frameworks/VideoToolbox.framework/VideoToolbox", RTLD_NOW);
	OSStatus (*restrictDecoders)(uint32_t, const CMVideoCodecType *, CMItemCount) = image ? dlsym(image, "VTRestrictVideoDecoders") : NULL;
	if (restrictDecoders && !restrictDecoders(TsumugiAllRestrictions, allowed, sizeof allowed / sizeof *allowed)) TsumugiStopOfferingH264();
}

static void TsumugiPreparePicture(CGImageSourceRef source) {
	static dispatch_once_t check, once;
	static bool pageProcess;
	dispatch_once(&check, ^{ pageProcess = [NSProcessInfo.processInfo.processName containsString:@"WebContent"]; });
	if (!pageProcess || !source || atomic_load(&TsumugiCallStarted)) return;

	NSString *type = (__bridge NSString *)CGImageSourceGetType(source);
	if (![@[@"public.heic", @"public.heics", @"public.heif", @"public.heifs", @"public.avif", @"public.avis"] containsObject:type ?: @""]) return;

	dispatch_once(&once, ^{ TsumugiDecodePicturesHere(); });
}

CGImageRef TsumugiCreateImage(CGImageSourceRef source, size_t index, CFDictionaryRef options) {
	TsumugiPreparePicture(source);
	return CGImageSourceCreateImageAtIndex(source, index, options);
}

CGImageRef TsumugiCreateThumbnail(CGImageSourceRef source, size_t index, CFDictionaryRef options) {
	TsumugiPreparePicture(source);
	return CGImageSourceCreateThumbnailAtIndex(source, index, options);
}

OSStatus TsumugiCreateDecoder(CFAllocatorRef allocator, CMVideoFormatDescriptionRef format, CFDictionaryRef decoder, CFDictionaryRef attributes, const VTDecompressionOutputCallbackRecord *callback, VTDecompressionSessionRef *session) {
	atomic_store(&TsumugiCallStarted, true);
	return VTDecompressionSessionCreate(allocator, format, decoder, attributes, callback, session);
}

OSStatus TsumugiCreateEncoder(CFAllocatorRef allocator, int32_t width, int32_t height, CMVideoCodecType codec, CFDictionaryRef encoder, CFDictionaryRef attributes, CFAllocatorRef dataAllocator, VTCompressionOutputCallback callback, void *context, VTCompressionSessionRef *session) {
	atomic_store(&TsumugiCallStarted, true);
	return VTCompressionSessionCreate(allocator, width, height, codec, encoder, attributes, dataAllocator, callback, context, session);
}
