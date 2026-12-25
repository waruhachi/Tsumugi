#import "TsumugiTextures.h"

// CVE-2025-14174: ANGLE sizes a buffer by the image height a page has set, even where that setting means nothing, and then writes past its end.
// Newer versions leave the setting out of flat uploads. These do the same around the versions here.

enum {
	TsumugiSkipImages = 0x806D,
	TsumugiImageHeight = 0x806E,
	TsumugiRefusedLevel = -1,
};

typedef struct {
	int skipImages;
	int imageHeight;
} TsumugiUnpacking;

static os_unfair_lock TsumugiUnpackingLock = OS_UNFAIR_LOCK_INIT;
static NSMutableDictionary<NSNumber *, NSValue *> *TsumugiUnpackings;
static _Atomic bool TsumugiUnpackingUsed;

static void *TsumugiGraphicsFunction(const char *name) {
	static void *image;
	static dispatch_once_t once;
	dispatch_once(&once, ^{
		Dl_info info;
		if (!dladdr((const void *)TsumugiGraphicsFunction, &info)) return;

		NSString *folder = [@(info.dli_fname) stringByDeletingLastPathComponent];
		image = dlopen([folder stringByAppendingPathComponent:@"TsumugiANGLE.dylib"].fileSystemRepresentation, RTLD_NOW);
	});

	void *function = image ? dlsym(image, name) : NULL;
	if (!function) abort();

	return function;
}

#define TSUMUGI_GRAPHICS(function, name) \
	({ \
		static __typeof__(&function) original; \
		static dispatch_once_t once; \
		dispatch_once(&once, ^{ original = (__typeof__(&function))TsumugiGraphicsFunction(name); }); \
		original; \
	})

static NSNumber *TsumugiCurrentContext(void) {
	static void *(*current)(void);
	static dispatch_once_t once;
	dispatch_once(&once, ^{ current = (void *(*)(void))TsumugiGraphicsFunction("EGL_GetCurrentContext"); });

	return @((uintptr_t)current());
}

static TsumugiUnpacking TsumugiCurrentUnpacking(void) {
	TsumugiUnpacking unpacking = {0};
	if (!atomic_load(&TsumugiUnpackingUsed)) return unpacking;

	NSNumber *context = TsumugiCurrentContext();
	os_unfair_lock_lock(&TsumugiUnpackingLock);
	[TsumugiUnpackings[context] getValue:&unpacking size:sizeof unpacking];
	os_unfair_lock_unlock(&TsumugiUnpackingLock);

	return unpacking;
}

void TsumugiPixelStorei(TsumugiGLenum name, int value) {
	TSUMUGI_GRAPHICS(TsumugiPixelStorei, "GL_PixelStorei")(name, value);
	if ((name != TsumugiSkipImages && name != TsumugiImageHeight) || value < 0) return;

	TsumugiUnpacking unpacking = TsumugiCurrentUnpacking();
	if (name == TsumugiSkipImages) unpacking.skipImages = value;
	else
		unpacking.imageHeight = value;

	NSNumber *context = TsumugiCurrentContext();
	os_unfair_lock_lock(&TsumugiUnpackingLock);
	if (!TsumugiUnpackings) TsumugiUnpackings = [NSMutableDictionary dictionary];
	TsumugiUnpackings[context] = [NSValue valueWithBytes:&unpacking objCType:@encode(TsumugiUnpacking)];
	os_unfair_lock_unlock(&TsumugiUnpackingLock);
	atomic_store(&TsumugiUnpackingUsed, true);
}

unsigned TsumugiDestroyContext(void *display, void *context) {
	os_unfair_lock_lock(&TsumugiUnpackingLock);
	[TsumugiUnpackings removeObjectForKey:@((uintptr_t)context)];
	os_unfair_lock_unlock(&TsumugiUnpackingLock);

	return TSUMUGI_GRAPHICS(TsumugiDestroyContext, "EGL_DestroyContext")(display, context);
}

static void TsumugiUploadFlat(dispatch_block_t upload) {
	TsumugiUnpacking unpacking = TsumugiCurrentUnpacking();
	void (*store)(TsumugiGLenum, int) = TSUMUGI_GRAPHICS(TsumugiPixelStorei, "GL_PixelStorei");
	if (unpacking.skipImages) store(TsumugiSkipImages, 0);
	if (unpacking.imageHeight) store(TsumugiImageHeight, 0);

	upload();

	if (unpacking.skipImages) store(TsumugiSkipImages, unpacking.skipImages);
	if (unpacking.imageHeight) store(TsumugiImageHeight, unpacking.imageHeight);
}

// Layers that are shorter than the texture would overlap, so ANGLE is given a level it refuses.
static int TsumugiSafeLevel(int level, int height) {
	int imageHeight = TsumugiCurrentUnpacking().imageHeight;
	return imageHeight && imageHeight < height ? TsumugiRefusedLevel : level;
}

void TsumugiTexImage2D(TsumugiGLenum target, int level, int internalFormat, int width, int height, int border, TsumugiGLenum format, TsumugiGLenum type, int size, const void *pixels) {
	TsumugiUploadFlat(^{
		TSUMUGI_GRAPHICS(TsumugiTexImage2D, "GL_TexImage2DRobustANGLE")(target, level, internalFormat, width, height, border, format, type, size, pixels);
	});
}

void TsumugiTexSubImage2D(TsumugiGLenum target, int level, int x, int y, int width, int height, TsumugiGLenum format, TsumugiGLenum type, int size, const void *pixels) {
	TsumugiUploadFlat(^{
		TSUMUGI_GRAPHICS(TsumugiTexSubImage2D, "GL_TexSubImage2DRobustANGLE")(target, level, x, y, width, height, format, type, size, pixels);
	});
}

void TsumugiTexImage3D(TsumugiGLenum target, int level, int internalFormat, int width, int height, int depth, int border, TsumugiGLenum format, TsumugiGLenum type, int size, const void *pixels) {
	TSUMUGI_GRAPHICS(TsumugiTexImage3D, "GL_TexImage3DRobustANGLE")(target, TsumugiSafeLevel(level, height), internalFormat, width, height, depth, border, format, type, size, pixels);
}

void TsumugiTexSubImage3D(TsumugiGLenum target, int level, int x, int y, int z, int width, int height, int depth, TsumugiGLenum format, TsumugiGLenum type, int size, const void *pixels) {
	TSUMUGI_GRAPHICS(TsumugiTexSubImage3D, "GL_TexSubImage3DRobustANGLE")(target, TsumugiSafeLevel(level, height), x, y, z, width, height, depth, format, type, size, pixels);
}
