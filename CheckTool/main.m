#import "main.h"

// iOS 17 draws pages in WebKit's GPU process, and some jailbreaks can't load tweaks there. This tool is signed to run in that process's sandbox and tries to load the same files. It fails if they are refused.
int main(int argc, char *argv[]) {
	@autoreleasepool {
#if !DEBUG
		if (@available(iOS 17, *)) {
			if (!TsumugiIsNeeded()) return EXIT_SUCCESS;
		} else {
			return EXIT_SUCCESS;
		}
#endif

		// Without the sandbox, loading the files would prove nothing.
		if (!sandbox_check(getpid(), NULL, 0)) return EXIT_FAILURE;

		NSString *helper = jbroot(@"/Library/MobileSubstrate/DynamicLibraries/TsumugiHelper.dylib");
		NSString *library = [@(TsumugiLibraryFolder()) stringByAppendingPathComponent:@"TsumugiWebKit.dylib"];

		for (NSString *path in @[helper, library]) {
			if (dlopen(path.fileSystemRepresentation, RTLD_NOW)) continue;

			fprintf(stderr, "%s\n", dlerror());
			return EXIT_FAILURE;
		}

		return EXIT_SUCCESS;
	}
}
