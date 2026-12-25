#import "TsumugiMedia.h"

// iOS 16 only lets the GPU process reach the media services. Ours does its work in the web process, so the app looks them up and hands them over.
// These are the playback services from the GPU process's own sandbox, without the ones for the camera and microphone.
static NSArray<NSString *> *TsumugiMediaServices(void) {
	return @[
		@"com.apple.audio.AURemoteIOServer",
		@"com.apple.audio.AudioComponentRegistrar",
		@"com.apple.audio.AudioQueueServer",
		@"com.apple.audio.AudioSession",
		@"com.apple.coremedia.admin",
		@"com.apple.coremedia.asset.xpc",
		@"com.apple.coremedia.assetimagegenerator.xpc",
		@"com.apple.coremedia.audiodeviceclock.xpc",
		@"com.apple.coremedia.audioprocessingtap.xpc",
		@"com.apple.coremedia.compressionsession",
		@"com.apple.coremedia.cpe.xpc",
		@"com.apple.coremedia.cpeprotector.xpc",
		@"com.apple.coremedia.customurlloader.xpc",
		@"com.apple.coremedia.decompressionsession",
		@"com.apple.coremedia.endpoint.xpc",
		@"com.apple.coremedia.figcontentkeysession.xpc",
		@"com.apple.coremedia.figcpecryptor",
		@"com.apple.coremedia.formatreader.xpc",
		@"com.apple.coremedia.mediaparserd.formatreader.xpc",
		@"com.apple.coremedia.player.xpc",
		@"com.apple.coremedia.remaker",
		@"com.apple.coremedia.remotequeue",
		@"com.apple.coremedia.routediscoverer.xpc",
		@"com.apple.coremedia.routingcontext.xpc",
		@"com.apple.coremedia.routingsessionmanager.xpc",
		@"com.apple.coremedia.samplebufferaudiorenderer.xpc",
		@"com.apple.coremedia.samplebufferrendersynchronizer.xpc",
		@"com.apple.coremedia.sandboxserver.xpc",
		@"com.apple.coremedia.sts",
		@"com.apple.coremedia.systemcontroller.xpc",
		@"com.apple.coremedia.videoqueue",
		@"com.apple.coremedia.visualcontext.xpc",
		@"com.apple.coremedia.volumecontroller.xpc",
		@"com.apple.mediaremoted.xpc",
	];
}

static void TsumugiAddMediaServices(xpc_object_t bootstrap) {
	xpc_object_t services = xpc_dictionary_create(NULL, NULL, 0);
	for (NSString *service in TsumugiMediaServices()) {
		mach_port_t port = MACH_PORT_NULL;
		kern_return_t result = bootstrap_look_up(bootstrap_port, service.UTF8String, &port);
		if (result || !MACH_PORT_VALID(port)) {
#if DEBUG
			xpc_dictionary_set_int64(bootstrap, [@"missing " stringByAppendingString:service].UTF8String, result);
#endif
			continue;
		}

		xpc_dictionary_set_mach_send(services, service.UTF8String, port);
		mach_port_deallocate(mach_task_self(), port);
	}

	xpc_dictionary_set_value(bootstrap, "TsumugiServices", services);
}

// Without a GPU process, iOS 16's WebKit asks for the same access when it opens a page. Later ones no longer do.
static void TsumugiAddGraphics(xpc_object_t bootstrap) {
	xpc_object_t tokens = xpc_array_create(NULL, 0);
	for (NSString *class in @[@"AGXDeviceUserClient", @"IOGPU", @"IOSurfaceRootUserClient", @"IOSurfaceAcceleratorClient"]) {
		char *token = sandbox_extension_issue_iokit_registry_entry_class("com.apple.webkit.extension.iokit", class.UTF8String, 0);
		if (!token) continue;

		xpc_array_set_string(tokens, XPC_ARRAY_APPEND, token);
		free(token);
	}

	xpc_dictionary_set_value(bootstrap, "TsumugiGraphics", tokens);
}

void TsumugiAddMedia(xpc_connection_t connection, xpc_object_t bootstrap) {
	const char *name = xpc_connection_get_name(connection);
	if (!name || !strstr(name, "WebContent")) return;

	TsumugiAddMediaServices(bootstrap);
	TsumugiAddGraphics(bootstrap);
}

// WebKit takes video frames in their own format, which is compressed. Converting that needs hardware the web process can't use, so it asks for a plain format.
void TsumugiPrepareVideoOutput(void) {
	if (![NSProcessInfo.processInfo.processName containsString:@"WebContent"]) return;

	Class class = NSClassFromString(@"AVPlayerItemVideoOutput");
	if (!class) return;

	static dispatch_once_t once;
	dispatch_once(&once, ^{
		SEL selector = NSSelectorFromString(@"initWithPixelBufferAttributes:");
		Method method = class_getInstanceMethod(class, selector);
		void *(*original)(void *, SEL, NSDictionary *) = (void *(*)(void *, SEL, NSDictionary *))method_getImplementation(method);
		NSDictionary *plain = @{
			(__bridge NSString *)kCVPixelBufferPixelFormatTypeKey: @(kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange),
			(__bridge NSString *)kCVPixelBufferIOSurfacePropertiesKey: @{},
		};

		method_setImplementation(method, imp_implementationWithBlock(^(void *output, NSDictionary *attributes) {
			return original(output, selector, attributes ?: plain);
		}));
	});
}
