#import <SafariServices/SafariServices.h>
#import <UIKit/UIKit.h>
#import <WebKit/WebKit.h>
#import <dlfcn.h>
#import <objc/runtime.h>

extern char *sandbox_extension_issue_file(const char *extensionClass, const char *path, uint32_t flags);

static NSString *TsumugiTestPage(void) {
	return [NSString stringWithContentsOfFile:[NSBundle.mainBundle pathForResource:@"page" ofType:@"html"] encoding:NSUTF8StringEncoding error:nil];
}

// Stands for what apps do with WebKit's classes: extend them, add to them and look them up by name.
@interface TsumugiTestView : WKWebView
@property (nonatomic, copy) NSString *note;
@end

@implementation TsumugiTestView

- (instancetype)initWithFrame:(CGRect)frame configuration:(WKWebViewConfiguration *)configuration {
	if ((self = [super initWithFrame:frame configuration:configuration])) _note = @"note kept";
	return self;
}

@end

@interface WKWebView (TsumugiTest)
- (NSString *)tsumugiCategoryMethod;
@end

@implementation WKWebView (TsumugiTest)

- (NSString *)tsumugiCategoryMethod {
	return NSStringFromClass(self.class);
}

@end

@interface TsumugiTestDelegate : UIResponder <UIApplicationDelegate, WKNavigationDelegate, WKScriptMessageHandler>
@property (nonatomic, strong) UIWindow *window;
@property (nonatomic, strong) WKWebView *webView;
@property (nonatomic, strong) NSMutableString *report;
- (void)record:(NSString *)line;
@end

@interface NSObject (TsumugiTest)
+ (NSArray *)_internalDebugFeatures;
+ (NSArray *)_experimentalFeatures;
+ (NSArray *)_features;
- (BOOL)_isEnabledForFeature:(id)feature;
- (NSString *)key;
@end

// iOS 16's Safari treats each node of the frame tree as a frame when an extension runs a script.
@interface WKWebView (TsumugiTestFrames)
- (void)_frames:(void (^)(id mainFrame))completion;
@end

@interface NSObject (TsumugiTestFrames)
- (NSArray *)childFrames;
- (id)_handle;
- (id)_parentFrameHandle;
- (uint64_t)frameID;
@end

@implementation TsumugiTestDelegate

- (void)record:(NSString *)line {
	if (!self.report) self.report = [NSMutableString string];
	[self.report appendFormat:@"%.3f %@\n", CFAbsoluteTimeGetCurrent(), line];

	NSString *path = [NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject stringByAppendingPathComponent:@"report.txt"];
	[self.report writeToFile:path atomically:YES encoding:NSUTF8StringEncoding error:nil];
}

- (BOOL)application:(UIApplication *)application didFinishLaunchingWithOptions:(NSDictionary *)options {
	WKWebViewConfiguration *configuration = [WKWebViewConfiguration new];
	[configuration.userContentController addScriptMessageHandler:self name:@"report"];
	NSString *watch = @"addEventListener('error', e => webkit.messageHandlers.report.postMessage('error: ' + e.message + ' ' + e.filename + ':' + e.lineno));"
					   "addEventListener('unhandledrejection', e => webkit.messageHandlers.report.postMessage('rejection: ' + e.reason));"
					   "window.ReactNativeWebView = { postMessage: m => webkit.messageHandlers.report.postMessage('bridge: ' + m) };";
#ifdef TSUMUGI_TEST_RESOLVERS
	watch = [watch stringByAppendingString:@"Promise.withResolvers ??= function() { let resolve, reject; const promise = new this((a, b) => { resolve = a; reject = b; }); return { promise, resolve, reject }; };"];
#endif
	[configuration.userContentController addUserScript:[[WKUserScript alloc] initWithSource:watch injectionTime:WKUserScriptInjectionTimeAtDocumentStart forMainFrameOnly:YES]];

	for (id feature in [[WKPreferences _internalDebugFeatures] arrayByAddingObjectsFromArray:[WKPreferences _experimentalFeatures]])
		if ([[feature key] hasPrefix:@"UseGPUProcess"]) [self record:[NSString stringWithFormat:@"%@ %d", [feature key], [configuration.preferences _isEnabledForFeature:feature]]];

	UIViewController *controller = [UIViewController new];
	self.window = [[UIWindow alloc] initWithFrame:UIScreen.mainScreen.bounds];
	self.webView = [[TsumugiTestView alloc] initWithFrame:self.window.bounds configuration:configuration];
	self.webView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
	self.webView.navigationDelegate = self;
	[controller.view addSubview:self.webView];
	self.window.rootViewController = controller;
	[self.window makeKeyAndVisible];

	[self record:[NSString stringWithFormat:@"WebKit from %s", class_getImageName(WKWebView.class)]];
	[self record:[NSString stringWithFormat:@"parent from %s, %@, category %@", class_getImageName([self.webView superclass]), [(TsumugiTestView *)self.webView note], [self.webView tsumugiCategoryMethod]]];
	[self record:[NSString stringWithFormat:@"by name %d %d, kind %d", NSClassFromString(@"WKWebView") == WKWebView.class, objc_getClass("WKWebView") == WKWebView.class, [self.webView isKindOfClass:WKWebView.class]]];
	[self.webView loadHTMLString:TsumugiTestPage() baseURL:[NSURL URLWithString:@"https://example.com/"]];
	dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 6 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
		[self record:[NSString stringWithFormat:@"loading %d progress %.2f", self.webView.loading, self.webView.estimatedProgress]];
		[self.webView _frames:^(id mainFrame) { [self checkFrame:mainFrame]; }];
		[self openNext];
	});
	return YES;
}

- (void)checkFrame:(id)node {
	@try {
		WKFrameInfo *frame = node;
		[self record:[NSString stringWithFormat:@"frame %d, id %d, parent %d, view %d, request %@, origin %@", frame.mainFrame, [[frame _handle] frameID] != 0, [[frame _parentFrameHandle] frameID] != 0, frame.webView == self.webView, frame.request.URL, frame.securityOrigin.host]];
		[self.webView evaluateJavaScript:@"document.body.id" inFrame:frame inContentWorld:WKContentWorld.defaultClientWorld completionHandler:^(id value, NSError *error) {
			[self record:[NSString stringWithFormat:@"script in frame: %@", value ?: error]];
		}];
	}
	@catch (NSException *exception) {
		[self record:[@"frame failed: " stringByAppendingString:exception.reason]];
	}

	for (id child in [node childFrames]) [self checkFrame:child];
}

- (void)inspect {
	WKWebView *webView = self.webView;
	[webView evaluateJavaScript:@"'react ' + [...document.querySelectorAll('*')].some(e => Object.keys(e).some(k => k.startsWith('__react'))) + ' | ' + location.href + ' | ' + document.title + ' | elements ' + document.querySelectorAll('*').length + ' | ' + document.body.innerText.slice(0, 300)" completionHandler:^(id value, NSError *error) {
		[self record:[NSString stringWithFormat:@"after 7 s: %@", value ?: error]];
	}];
	NSString *press = @"const shown = () => [...document.querySelectorAll('a,button')].filter(e => e.checkVisibility ? e.checkVisibility() : e.offsetParent).length;"
					   "const button = [...document.querySelectorAll('button')].find(e => /menu|sidebar|navigation/i.test(e.ariaLabel || e.innerText) && e.offsetParent && e.getBoundingClientRect().top < 120);"
					   "const before = shown() + ' expanded ' + button?.ariaExpanded; button?.click(); await new Promise(r => setTimeout(r, 1200));"
					   "return `pressed ${button?.ariaLabel || button?.innerText}: ${before} -> ${shown()} expanded ${button?.ariaExpanded}; react on document ${Object.keys(document).some(k => k.startsWith('__react'))}`;";
	[webView callAsyncJavaScript:press arguments:nil inFrame:nil inContentWorld:WKContentWorld.pageWorld completionHandler:^(id value, NSError *error) {
		[self record:[NSString stringWithFormat:@"%@", value ?: error]];
		[webView takeSnapshotWithConfiguration:nil completionHandler:^(UIImage *image, NSError *error) {
			static NSUInteger shot;
			NSString *name = [NSString stringWithFormat:@"shot-%lu.png", (unsigned long)++shot];
			NSString *directory = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject;
			[UIImagePNGRepresentation(image) writeToFile:[directory stringByAppendingPathComponent:name] atomically:YES];
			[self record:[NSString stringWithFormat:@"%@ %@", name, error ?: webView.URL]];
		}];
	}];
}

- (void)openNext {
	static NSUInteger next;
	NSArray<NSString *> *addresses = [[NSUserDefaults.standardUserDefaults stringForKey:@"urls"] componentsSeparatedByString:@","] ?: @[@"https://github.com/WebKit/WebKit", @"https://chatgpt.com/", @"safari https://github.com/WebKit/WebKit"];
	if (next == addresses.count) return;

	NSString *address = addresses[next++];
	[self record:[@"opening " stringByAppendingString:address]];
	if ([address hasPrefix:@"safari "]) {
		NSURL *url = [NSURL URLWithString:[address substringFromIndex:7]];
		[self.window.rootViewController presentViewController:[[SFSafariViewController alloc] initWithURL:url] animated:YES completion:nil];
		return;
	}

	[self.webView loadRequest:[NSURLRequest requestWithURL:[NSURL URLWithString:address]]];

	dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 7 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{ [self inspect]; });
	dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 11 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{ [self openNext]; });
}

- (void)webView:(WKWebView *)webView didStartProvisionalNavigation:(WKNavigation *)navigation {
	[self record:@"started"];
}

- (void)webView:(WKWebView *)webView didCommitNavigation:(WKNavigation *)navigation {
	[self record:@"committed"];
}

- (void)webView:(WKWebView *)webView didFinishNavigation:(WKNavigation *)navigation {
	[self record:@"finished"];
	[self record:[NSString stringWithFormat:@"web process %@", [webView valueForKey:@"_webProcessIdentifier"]]];
}

- (void)_webView:(WKWebView *)webView navigationDidFinishDocumentLoad:(WKNavigation *)navigation {
	[self record:@"document finished"];
}

- (void)_webView:(WKWebView *)webView didFinishLoadWithRequest:(NSURLRequest *)request inFrame:(WKFrameInfo *)frame {
	[self record:[NSString stringWithFormat:@"frame finished, main %d, %@", frame.mainFrame, request.URL]];
}

- (void)webView:(WKWebView *)webView didFailNavigation:(WKNavigation *)navigation withError:(NSError *)error {
	[self record:[NSString stringWithFormat:@"failed after commit %@", error]];
}

- (void)webView:(WKWebView *)webView didFailProvisionalNavigation:(WKNavigation *)navigation withError:(NSError *)error {
	[self record:[NSString stringWithFormat:@"failed %@", error]];
}

- (void)webViewWebContentProcessDidTerminate:(WKWebView *)webView {
	[self record:@"web process terminated"];
}

- (void)applicationDidEnterBackground:(UIApplication *)application {
	[self record:@"app in background"];
}

- (void)userContentController:(WKUserContentController *)controller didReceiveScriptMessage:(WKScriptMessage *)message {
	[self record:[NSString stringWithFormat:@"page: %@", message.body]];
}

@end

int main(int argc, char *argv[]) {
	@autoreleasepool {
		NSString *directory = [NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject stringByAppendingPathComponent:@"helpers"];
		[NSFileManager.defaultManager createDirectoryAtPath:directory withIntermediateDirectories:YES attributes:nil error:nil];
		char *write = sandbox_extension_issue_file("com.apple.app-sandbox.read-write", directory.fileSystemRepresentation, 0);
		setenv("TSUMUGI_REPORT", [NSString stringWithFormat:@"%@|%s", directory, write ?: ""].UTF8String, 1);
		freopen([directory stringByAppendingPathComponent:@"app.txt"].fileSystemRepresentation, "w", stderr);

		return UIApplicationMain(argc, argv, nil, NSStringFromClass(TsumugiTestDelegate.class));
	}
}
