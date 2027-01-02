#import "TsumugiPreferenceFunctions.h"

// Some apps change these settings with WebKit's hidden C functions. iOS's own crash with an object of ours, so they pass everything on.
// The originals aren't needed, because an app is only switched before it has any of iOS's objects. Every function added here has to be longer than TsumugiLongestPatch on all iOS versions.
void TsumugiSwitchPreferenceFunctions(void) {
	NSString *path = [@(TsumugiLibraryFolder()) stringByAppendingPathComponent:@"TsumugiWebKit.dylib"];
	void *system = dlopen(TSUMUGI_WEBKIT.fileSystemRepresentation, RTLD_LAZY | RTLD_NOLOAD);
	void *current = dlopen(path.fileSystemRepresentation, RTLD_LAZY | RTLD_NOLOAD);
	if (!system || !current) {
		TsumugiReport(@"functions not switched");
		return;
	}

	NSArray<NSString *> *settings = @[
		@"DeveloperExtrasEnabled",
		@"FileAccessFromFileURLsAllowed",
		@"JavaScriptEnabled",
		@"MediaSourceEnabled",
		@"PageCacheEnabled",
		@"UniversalAccessFromFileURLsAllowed",
		@"WebGLEnabled",
		@"WebSecurityEnabled",
	];

	for (NSString *setting in settings) {
		for (NSString *kind in @[@"Get", @"Set"]) {
			NSString *name = [NSString stringWithFormat:@"WKPreferences%@%@", kind, setting];
			void *function = dlsym(system, name.UTF8String);
			void *replacement = dlsym(current, name.UTF8String);
			if (!function || !replacement) {
				TsumugiReport(@"%@ not switched", name);
				continue;
			}

			MSHookFunction(function, replacement, NULL);
		}
	}
}
