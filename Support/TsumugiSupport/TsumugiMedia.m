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

static void TsumugiAppendToken(xpc_object_t tokens, char *token) {
	if (!token) return;

	xpc_array_set_string(tokens, XPC_ARRAY_APPEND, token);
	free(token);
}

// Without a GPU process, iOS 16's WebKit asks for the same access when it opens a page. Later ones no longer do.
static void TsumugiAddGraphics(xpc_object_t tokens) {
	for (NSString *class in @[@"AGXDeviceUserClient", @"IOGPU", @"IOSurfaceRootUserClient", @"IOSurfaceAcceleratorClient"]) {
		TsumugiAppendToken(tokens, sandbox_extension_issue_iokit_registry_entry_class("com.apple.webkit.extension.iokit", class.UTF8String, 0));
	}
}

// iOS 15 kills a web process that sends a message to a service it may not look up itself, even if the app handed it over.
static void TsumugiAllowMediaServices(xpc_object_t tokens) {
	if (@available(iOS 16, *)) return;

	for (NSString *service in TsumugiMediaServices()) {
		TsumugiAppendToken(tokens, sandbox_extension_issue_mach("com.apple.webkit.extension.mach", service.UTF8String, 0));
	}
}

void TsumugiAddMedia(xpc_connection_t connection, xpc_object_t bootstrap) {
	const char *name = xpc_connection_get_name(connection);
	if (!name || !strstr(name, "WebContent")) return;

	TsumugiAddMediaServices(bootstrap);

	xpc_object_t tokens = xpc_array_create(NULL, 0);
	TsumugiAddGraphics(tokens);
	TsumugiAllowMediaServices(tokens);
	xpc_dictionary_set_value(bootstrap, "TsumugiTokens", tokens);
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

static void TsumugiWaitForFrame(id<MTLSharedEvent> event, uint64_t value, MTLSharedEventNotificationBlock done, int tries) {
	if (event.signaledValue >= value || !tries) {
		done(event, value);
		return;
	}

	dispatch_after(dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_MSEC), dispatch_get_global_queue(QOS_CLASS_USER_INTERACTIVE, 0), ^{
		TsumugiWaitForFrame(event, value, done, tries - 1);
	});
}

// Metal tells WebKit when a WebGL frame is finished. Before iOS 16 the web process may not ask for that, and Metal then stops the process, so it looks at the event itself, for a second at most.
void TsumugiPrepareGraphicsFrames(void) {
	if (@available(iOS 16, *)) return;
	if (![NSProcessInfo.processInfo.processName containsString:@"WebContent"]) return;

	Class class = NSClassFromString(@"_MTLSharedEvent");
	if (!class) return;

	static dispatch_once_t once;
	dispatch_once(&once, ^{
		Method method = class_getInstanceMethod(class, @selector(notifyListener:atValue:block:));
		if (!method) return;

		method_setImplementation(method, imp_implementationWithBlock(^(id<MTLSharedEvent> event, MTLSharedEventListener *listener, uint64_t value, MTLSharedEventNotificationBlock done) {
			TsumugiWaitForFrame(event, value, done, 1000);
		}));
	});
}

// WebKit leaves the frames of calls and canvases in ordinary memory, where the GPU process picks them up. Without one they go straight to the screen, which needs an IOSurface.
static NSDictionary *TsumugiFrameAttributes(CFDictionaryRef attributes) {
	NSDictionary *wanted = (__bridge NSDictionary *)attributes;
	NSString *surface = (__bridge NSString *)kCVPixelBufferIOSurfacePropertiesKey;
	if (TsumugiUsesGPUProcess() || wanted[surface]) return wanted;

	NSMutableDictionary *changed = [NSMutableDictionary dictionaryWithDictionary:wanted ?: @{}];
	changed[surface] = @{};

	return changed;
}

static CVReturn TsumugiCreateFramePool(CFAllocatorRef allocator, CFDictionaryRef pool, CFDictionaryRef attributes, CVPixelBufferPoolRef *result) {
	return CVPixelBufferPoolCreate(allocator, pool, (__bridge CFDictionaryRef)TsumugiFrameAttributes(attributes), result);
}

static CVReturn TsumugiCreateFrame(CFAllocatorRef allocator, size_t width, size_t height, OSType format, CFDictionaryRef attributes, CVPixelBufferRef *result) {
	return CVPixelBufferCreate(allocator, width, height, format, (__bridge CFDictionaryRef)TsumugiFrameAttributes(attributes), result);
}

static CVReturn TsumugiCreateFrameWithBytes(CFAllocatorRef allocator, size_t width, size_t height, OSType format, void *bytes, size_t rowLength, CVPixelBufferReleaseBytesCallback release, void *context, CFDictionaryRef attributes, CVPixelBufferRef *result) {
	// A frame whose memory the caller keeps may still change, so only one that was handed over is copied.
	BOOL copies = !TsumugiUsesGPUProcess() && format == kCVPixelFormatType_32BGRA && bytes && release;
	if (!copies || TsumugiCreateFrame(allocator, width, height, format, attributes, result)) return CVPixelBufferCreateWithBytes(allocator, width, height, format, bytes, rowLength, release, context, attributes, result);

	CVPixelBufferLockBaseAddress(*result, 0);
	uint8_t *target = CVPixelBufferGetBaseAddress(*result);
	size_t targetLength = CVPixelBufferGetBytesPerRow(*result);
	for (size_t row = 0; row < height; row++) memcpy(target + row * targetLength, (const uint8_t *)bytes + row * rowLength, MIN(rowLength, targetLength));
	CVPixelBufferUnlockBaseAddress(*result, 0);

	release(context, bytes);
	return kCVReturnSuccess;
}

void *TsumugiFrameFunction(const char *name) {
	if (!strcmp(name, "CVPixelBufferPoolCreate")) return (void *)TsumugiCreateFramePool;
	if (!strcmp(name, "CVPixelBufferCreate")) return (void *)TsumugiCreateFrame;
	if (!strcmp(name, "CVPixelBufferCreateWithBytes")) return (void *)TsumugiCreateFrameWithBytes;

	return NULL;
}
