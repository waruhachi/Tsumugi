#import "TsumugiDecoding.h"

enum {
	TsumugiRunInProcess = 1,
	TsumugiAllRestrictions = 15,
};

static _Thread_local BOOL TsumugiMakingPictureDecoder;
static Boolean (*TsumugiSystemIsServer)(void);

static Boolean TsumugiIsServer(void) {
	return TsumugiMakingPictureDecoder || TsumugiSystemIsServer();
}

static Boolean TsumugiDecodesInProcess(void) {
	return YES;
}

%group TsumugiPictureDecoders

%hookf(OSStatus, VTTileDecompressionSessionCreate, CFAllocatorRef allocator, CMVideoFormatDescriptionRef format, CFDictionaryRef decoder, const void *callback, void *context, void **session) {
	TsumugiMakingPictureDecoder = YES;
	OSStatus status = %orig;
	TsumugiMakingPictureDecoder = NO;

	return status;
}

%hookf(OSStatus, VTDecompressionSessionCreateWithOptions, CFAllocatorRef allocator, CMVideoFormatDescriptionRef format, CFDictionaryRef decoder, CFDictionaryRef buffers, const VTDecompressionOutputCallbackRecord *callback, CFDictionaryRef options, VTDecompressionSessionRef *session) {
	CMVideoCodecType type = format ? CMFormatDescriptionGetMediaSubType(format) : 0;
	TsumugiMakingPictureDecoder = type == kCMVideoCodecType_HEVC || type == kCMVideoCodecType_HEVCWithAlpha;
	OSStatus status = %orig;
	TsumugiMakingPictureDecoder = NO;

	return status;
}

%end

// iOS 14 and 15 decode in the page's process when it is a server's. Pages say so only while a decoder for a picture is made, so videos and calls stay as they are.
static void TsumugiDecodePicturesHere(void *image) {
	void *media = dlopen("/System/Library/Frameworks/CoreMedia.framework/CoreMedia", RTLD_NOW);
	void *frames = dlsym(image, "VTDecompressionSessionCreateWithOptions"), *tiles = dlsym(image, "VTTileDecompressionSessionCreate");

	// Pages never use the two functions whose room holds the hooks.
	TsumugiHookShortFunction(dlsym(media, "FigServer_IsServerProcess"), dlsym(media, "CMTimeCodeFormatDescriptionCopyAsBigEndianTimeCodeDescriptionBlockBuffer"), (void *)TsumugiIsServer, (void **)&TsumugiSystemIsServer);
	if (frames && tiles) %init(TsumugiPictureDecoders, VTDecompressionSessionCreateWithOptions = frames, VTTileDecompressionSessionCreate = tiles);

	// From iOS 15 the picture library asks as well.
	TsumugiHookShortFunction(dlsym(image, "VTAreVideoDecodersRunningInProcess"), dlsym(image, "VTMultiPassStorageCreate"), (void *)TsumugiDecodesInProcess, NULL);
}

// HEIC and AVIF pictures come out black unless the page's process decodes them itself. It has to say so before anything asks for a decoder, and the first video on a page already does.
void TsumugiDecodeInPageProcess(void) {
	void *image = dlopen("/System/Library/Frameworks/VideoToolbox.framework/VideoToolbox", RTLD_NOW);
	if (!image) return;

	// With a GPU process, pages only decode pictures, and WebKit asks for the same.
	if (@available(iOS 17, *)) {
		static const CMVideoCodecType pictures[] = {kCMVideoCodecType_HEVC, kCMVideoCodecType_HEVCWithAlpha, kCMVideoCodecType_AV1};

		OSStatus (*restrictDecoders)(uint32_t, const CMVideoCodecType *, CMItemCount) = dlsym(image, "VTRestrictVideoDecoders");
		if (restrictDecoders) restrictDecoders(TsumugiAllRestrictions, pictures, sizeof pictures / sizeof *pictures);
		return;
	}

	OSStatus (*applyRestrictions)(uint32_t) = dlsym(image, "VTApplyRestrictions");
	if (applyRestrictions) applyRestrictions(TsumugiRunInProcess);
	else TsumugiDecodePicturesHere(image);
}
