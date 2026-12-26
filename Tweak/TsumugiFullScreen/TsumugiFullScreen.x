#import "TsumugiFullScreen.h"

%group TsumugiFullScreen

// This WebKit leaves a full-screen video to a view that only iOS 17.4 and later have, so it would stay black. The view around that one can show it too, and did so in earlier versions.
%hookf(void, TsumugiCreateLayerHostView, void **result, void *manager, uint64_t element, uint32_t layer, const void *size, float scale) {
	%orig;
	[(__bridge WKLayerHostView *)*result setContextID:layer];
}

%end

void TsumugiShowFullScreenVideo(void) {
	NSString *path = [@(TsumugiLibraryFolder()) stringByAppendingPathComponent:@"TsumugiWebKit.dylib"];
	void *library = dlopen(path.fileSystemRepresentation, RTLD_LAZY | RTLD_NOLOAD);
	void *function = library ? dlsym(library, "TsumugiCreateLayerHostView") : NULL;
	if (!function) {
		TsumugiReport(@"full-screen video not set up");
		return;
	}

	%init(TsumugiFullScreen, TsumugiCreateLayerHostView = function);
}
