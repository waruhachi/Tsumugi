#import "TsumugiFallback.h"

static NSString *TsumugiFallbackSource;

// The classes are looked up by name, so apps that don't use WebKit don't load it because of this.
static void TsumugiAddFallback(WKUserContentController *controller) {
	WKUserScript *script = [[%c(WKUserScript) alloc] initWithSource:TsumugiFallbackSource injectionTime:0 forMainFrameOnly:NO];
	if (controller && script) [controller addUserScript:script];
}

%group TsumugiFallback

%hook WKUserContentController

- (instancetype)init {
	self = %orig;
	TsumugiAddFallback(self);
	return self;
}

// Apps use these to take their own scripts away again.
- (void)removeAllUserScripts {
	%orig;
	TsumugiAddFallback(self);
}

- (void)_removeAllUserScriptsAssociatedWithContentWorld:(WKContentWorld *)world {
	%orig;
	if (world == [%c(WKContentWorld) pageWorld]) TsumugiAddFallback(self);
}

%end

%end

static void TsumugiHookFallback(const struct mach_header *header, intptr_t slide) {
	static BOOL done;
	if (done) return;

	Class class = %c(WKUserContentController);
	if (!class) return;

	done = YES;
	%init(TsumugiFallback, WKUserContentController = class);
}

void TsumugiStartFallback(void) {
	NSString *path = [TsumugiSettingsFolder() stringByAppendingPathComponent:@"Fallback.js"];
	TsumugiFallbackSource = [NSString stringWithContentsOfFile:path encoding:NSUTF8StringEncoding error:NULL];
	if (!TsumugiFallbackSource.length) return;

	// Runs once for every library that is already loaded, and again when an app loads WebKit later.
	_dyld_register_func_for_add_image(TsumugiHookFallback);
}
