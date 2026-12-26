#import "TsumugiMissingSymbols.h"

static CFDictionaryRef TsumugiCopyAttachments(CVBufferRef buffer, CVAttachmentMode mode) {
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
	CFDictionaryRef attachments = CVBufferGetAttachments(buffer, mode);
#pragma clang diagnostic pop

	return attachments ? CFRetain(attachments) : NULL;
}

static void TsumugiIgnoreOwner(CGContextRef context, uint32_t identity) {
}

// iOS 14 has no list of trackers to ask.
static void *TsumugiTrackerDisposition(void *application, CFArrayRef domains, void *context, CFIndex *index) {
	return NULL;
}

static void *TsumugiStandIn(const char *name) {
	if (!strcmp(name, "CVBufferCopyAttachments")) return (void *)TsumugiCopyAttachments;
	if (!strcmp(name, "CGContextSetOwnerIdentity")) return (void *)TsumugiIgnoreOwner;
	if (!strcmp(name, "NEHelperTrackerGetDisposition")) return (void *)TsumugiTrackerDisposition;

	static const char *constants[] = {
		"AVAudioSessionSpatialPlaybackCapabilitiesChangedNotification",
		"AVSpeechSynthesisAvailableVoicesDidChangeNotification",
		"NSPresentationIntentAttributeName",
		"UIAccessibilityAcceptedInlineTextCompletion",
		"UIAccessibilityInlineTextCompletion",
		"VNBarcodeSymbologyCodabar",
		"VNBarcodeSymbologyGS1DataBar",
		"VNBarcodeSymbologyGS1DataBarExpanded",
		"VNBarcodeSymbologyGS1DataBarLimited",
		"VNBarcodeSymbologyMicroPDF417",
		"VNBarcodeSymbologyMicroQR",
		"kDDContextMenuWantsPreviewKey",
	};

	enum { count = sizeof(constants) / sizeof(constants[0]) };

	static CFStringRef values[count];
	static dispatch_once_t once;
	dispatch_once(&once, ^{
		for (int index = 0; index < count; index++) values[index] = CFStringCreateWithCString(NULL, constants[index], kCFStringEncodingASCII);
	});

	for (int index = 0; index < count; index++)
		if (!strcmp(name, constants[index])) return &values[index];

	return NULL;
}

// Before iOS 16, WebKit stops the app when one of the stand-ins is missing. A constant is found by the address of its variable.
void *TsumugiFindSymbol(void *image, const char *name) {
	void *symbol = dlsym(image, name);
	if (symbol) return TsumugiFrameFunction(name) ?: symbol;
	if (!name) return NULL;
	if (@available(iOS 16, *)) return NULL;

	return TsumugiStandIn(name);
}
