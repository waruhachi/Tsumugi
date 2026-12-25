#import "TsumugiPlatform.h"

// iOS 16's dyld doesn't know the release names of later SDKs and answers no for every app.
// Release names are packed as year, month, revision: September 2023 is iOS 17.0, March 2023 iOS 16.4.
bool TsumugiProgramSDKAtLeast(TsumugiBuildVersion version) {
	uint32_t year = version.version >> 16;
	uint32_t month = (version.version >> 8) & 0xFF;
	if (version.platform != UINT32_MAX || year < 2023) return dyld_program_sdk_at_least(version);

	uint32_t required = month < 9 ? (year - 2007) << 16 | 4 << 8 : (year - 2006) << 16;
	return dyld_get_program_sdk_version() >= required;
}

extern const struct mach_header_64 __dso_handle;

static NSData *TsumugiSystemShaders(void) {
	for (uint32_t index = 0; index < _dyld_image_count(); index++) {
		const char *name = _dyld_get_image_name(index);
		if (!name || !strstr(name, "/WebCore.framework/Frameworks/libANGLE-shared.dylib")) continue;

		unsigned long size = 0;
		const uint8_t *data = getsectiondata((const struct mach_header_64 *)_dyld_get_image_header(index), "__TEXT", "__const", &size);
		const uint8_t *shaders = data ? memmem(data, size, "MTLB", 4) : NULL;
		if (!shaders || (size_t)(data + size - shaders) < 24) continue;

		uint64_t length;
		memcpy(&length, shaders + 16, sizeof length);
		if (length <= (uint64_t)(data + size - shaders)) return [NSData dataWithBytesNoCopy:(void *)shaders length:length freeWhenDone:NO];
	}

	// iOS 14 doesn't have them. Ours are built from the same source.
	unsigned long size = 0;
	uint8_t *shaders = getsectiondata(&__dso_handle, "__TEXT", "__shaders", &size);
	return shaders ? [NSData dataWithBytesNoCopy:shaders length:size freeWhenDone:NO] : nil;
}

// ANGLE's built-in Metal library needs iOS 17. The system's ANGLE has one with the same functions.
dispatch_data_t TsumugiDispatchData(const void *buffer, size_t size, dispatch_queue_t queue, dispatch_block_t destructor) {
	if (size > 4 && !memcmp(buffer, "MTLB", 4)) {
		NSData *shaders = TsumugiSystemShaders();
		if (shaders) return dispatch_data_create(shaders.bytes, shaders.length, queue, ^{});
	}

	return dispatch_data_create(buffer, size, queue, destructor);
}

// Converter/thread_slots.py moves the code that uses these two slots, so Apple's WebKit keeps its own.
int TsumugiThreadKeyInit(int key, void (*destructor)(void *)) {
	BOOL moved = key == 92 || key == 94;
	return pthread_key_init_np(moved ? key - 30 : key, destructor);
}
