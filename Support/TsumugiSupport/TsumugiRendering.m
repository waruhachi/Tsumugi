#import "TsumugiRendering.h"

enum {
	TsumugiRestartsPictures = 1 << 1,
};

// When an app asks for a complete frame, WebKit throws away the pictures it is still decoding and starts them again. It then forgets to answer the page's image.decode(). Left alone, they show up as soon as they are ready.
void TsumugiFinishRendering(void *page, TsumugiRenderingFlags flags) {
	static void (*finish)(void *page, TsumugiRenderingFlags flags);
	static dispatch_once_t once;
	dispatch_once(&once, ^{
		void *library = dlopen(TsumugiSiblingPath(@"TsumugiWebCore.dylib").fileSystemRepresentation, RTLD_NOW);
		finish = library ? dlsym(library, "_ZN7WebCore4Page23finalizeRenderingUpdateEN3WTF9OptionSetINS_28FinalizeRenderingUpdateFlagsEEE") : NULL;
	});

	flags.value &= ~TsumugiRestartsPictures;
	finish(page, flags);
}
