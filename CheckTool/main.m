#import "main.h"

// Where the jailbreak keeps its files. Empty on rootful.
static NSString *TsumugiCheckRoot(void) {
	char path[PATH_MAX];
	uint32_t size = sizeof(path);
	if (_NSGetExecutablePath(path, &size)) return nil;

	NSString *program = @(path);
	if (![program hasSuffix:TSUMUGI_CHECK_PATH]) return nil;

	return [program substringToIndex:program.length - TSUMUGI_CHECK_PATH.length];
}

// Prints everything that isn't part of iOS. The jailbreak's own library is there if this program was treated like WebKit's processes.
static void TsumugiCheckPrintImages(void) {
	for (uint32_t index = 0; index < _dyld_image_count(); index++) {
		const char *name = _dyld_get_image_name(index);
		if (name && !_dyld_shared_cache_contains_path(name)) fprintf(stderr, "started with %s\n", name);
	}
}

// iOS 17 draws pages in WebKit's GPU process, and some jailbreaks can't load tweaks there. This tool is signed to run in that process's sandbox and tries to load the same files.
// It can't link anything of the jailbreak's, because the sandbox may keep it from starting then.
int main(int argc, char *argv[]) {
	@autoreleasepool {
		// Tsumugi isn't used there.
		if (@available(iOS 17.7, *)) return TsumugiCheckLoads;

		TsumugiCheckPrintImages();

		if (!sandbox_check(getpid(), NULL, 0)) {
			fprintf(stderr, "started without a sandbox, so loading the files would prove nothing\n");
			return TsumugiCheckUntested;
		}

		NSString *root = TsumugiCheckRoot();
		if (!root) {
			fprintf(stderr, "started from an unknown folder\n");
			return TsumugiCheckUntested;
		}

		NSString *helper = @"/Library/MobileSubstrate/DynamicLibraries/TsumugiHelper.dylib";
		NSString *library = @TSUMUGI_FOLDER "/16/TsumugiWebKit.dylib";

		for (NSString *file in @[helper, library]) {
			// If loading it ends this program, this is the last line.
			NSString *path = [root stringByAppendingString:file];
			fprintf(stderr, "loading %s\n", path.fileSystemRepresentation);
			if (dlopen(path.fileSystemRepresentation, RTLD_NOW)) continue;

			fprintf(stderr, "%s\n", dlerror());
			return TsumugiCheckRefused;
		}

		return TsumugiCheckLoads;
	}
}
