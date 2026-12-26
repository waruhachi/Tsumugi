#import "TsumugiHelper.h"

static xpc_object_t bootstrap;

#if DEBUG
static void TsumugiHelperReport(NSString *line) {
	static FILE *report;
	static dispatch_once_t once;
	dispatch_once(&once, ^{
		const char *value = xpc_dictionary_get_string(bootstrap, "TsumugiReport");
		NSArray<NSString *> *parts = value ? [@(value) componentsSeparatedByString:@"|"] : nil;
		if (parts.count != 2) return;

		sandbox_extension_consume(parts[1].UTF8String);
		NSString *name = [NSProcessInfo.processInfo.arguments.firstObject.lastPathComponent stringByAppendingPathExtension:@"txt"];
		report = fopen([parts[0] stringByAppendingPathComponent:name].fileSystemRepresentation, "a");
		if (!report) return;

		setvbuf(report, NULL, _IONBF, 0);
		dup2(fileno(report), STDERR_FILENO);
	});

	if (report) fprintf(report, "%d %s\n", getpid(), line.UTF8String);
}
#else
#define TsumugiHelperReport(...)
#endif

static int TsumugiServiceMain(int argc, const char **argv) {
	BOOL page = [NSProcessInfo.processInfo.processName containsString:@"WebContent"];

	TsumugiSupportNewBlocks();
	if (page) TsumugiDecodeInPageProcess();

	NSString *path = [@(TsumugiLibraryFolder()) stringByAppendingPathComponent:@"TsumugiWebKit.dylib"];
	void *image = dlopen(path.fileSystemRepresentation, RTLD_NOW);
	if (!image) {
		TsumugiHelperReport(@(dlerror()));
		exit(EXIT_FAILURE);
	}

	// Only the web process loads other libraries that use WebKit, such as Safari's own code.
	if (page) {
		TsumugiUseServices(bootstrap);
		TsumugiSwitchStart(TsumugiLibraryFolder(), @[TSUMUGI_WEBKIT, TSUMUGI_JAVASCRIPTCORE], ^{
			TsumugiSwitchFunctions();
		});
	}

	int (*serviceMain)(int, const char **) = dlsym(image, "WKXPCServiceMain");
	TsumugiHelperReport([NSString stringWithFormat:@"starting %p", serviceMain]);
	return serviceMain(argc, argv);
}

%ctor {
	bootstrap = xpc_copy_bootstrap();
	if (!bootstrap || xpc_get_type(bootstrap) != XPC_TYPE_DICTIONARY) return;

	const char *version = xpc_dictionary_get_string(bootstrap, "Tsumugi");
	if (!version || strcmp(version, "17")) return;

#if DEBUG
	xpc_dictionary_apply(bootstrap, ^bool(const char *key, xpc_object_t value) {
		if (!strncmp(key, "missing ", 8)) TsumugiHelperReport([NSString stringWithFormat:@"%s: %lld", key, xpc_int64_get_value(value)]);
		return true;
	});
#endif

	// The function is 4 to 12 bytes long, too short to hook, so the helper's own import is changed instead.
	const TsumugiHeader *executable = TsumugiExecutable();
	__unused BOOL rebound = executable && TsumugiRebind(executable, "_WKXPCServiceMain", (void *)TsumugiServiceMain);
	TsumugiHelperReport([NSString stringWithFormat:@"loaded, rebound %d", rebound]);
}
