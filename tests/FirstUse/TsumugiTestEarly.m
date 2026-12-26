#import "TsumugiTestEarly.h"

// Uses the framework while the image that links this one still has its +load to run, like a tweak that uses a web view before the app starts.
__attribute__((constructor)) static void TsumugiUseEarly(void) {
	[WKView edition];
}
