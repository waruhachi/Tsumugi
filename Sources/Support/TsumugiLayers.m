#import "TsumugiLayers.h"

// WebKit reads and writes these itself.
static const char *const TsumugiProcessKey = "pid";
static const char *const TsumugiContextKey = "cid";
static const char *const TsumugiPortKey = "p";

@implementation TsumugiLayerHandle {
	uint64_t _process;
	uint64_t _context;
}

+ (instancetype)handleWithProcess:(uint64_t)process context:(uint64_t)context {
	TsumugiLayerHandle *handle = [self new];
	handle->_process = process;
	handle->_context = context;

	return handle;
}

+ (instancetype)handleWithXPCRepresentation:(xpc_object_t)representation error:(NSError **)error {
	return [self handleWithProcess:xpc_dictionary_get_uint64(representation, TsumugiProcessKey) context:xpc_dictionary_get_uint64(representation, TsumugiContextKey)];
}

- (xpc_object_t)createXPCRepresentation {
	xpc_object_t representation = xpc_dictionary_create(NULL, NULL, 0);
	xpc_dictionary_set_uint64(representation, TsumugiProcessKey, _process);
	xpc_dictionary_set_uint64(representation, TsumugiContextKey, _context);

	return representation;
}

@end

@implementation TsumugiLayerHierarchy {
	CAContext *_context;
}

+ (instancetype)layerHierarchyWithOptions:(NSDictionary *)options error:(NSError **)error {
	TsumugiLayerHierarchy *hierarchy = [self new];
	hierarchy->_context = [NSClassFromString(@"CAContext") remoteContextWithOptions:options];

	return hierarchy;
}

- (CALayer *)layer {
	return _context.layer;
}

- (void)setLayer:(CALayer *)layer {
	_context.layer = layer;
}

- (TsumugiLayerHandle *)handle {
	return [TsumugiLayerHandle handleWithProcess:(uint64_t)getpid() context:_context.contextId];
}

- (void)setFencePort:(mach_port_t)port {
	[_context setFencePort:port];
}

- (void)invalidate {
	[_context invalidate];
}

@end

@implementation TsumugiLayerCoordinator {
	mach_port_t _port;
}

+ (instancetype)coordinatorWithXPCRepresentation:(xpc_object_t)representation error:(NSError **)error {
	TsumugiLayerCoordinator *coordinator = [self new];
	coordinator->_port = xpc_dictionary_copy_mach_send(representation, TsumugiPortKey);

	return coordinator;
}

- (void)addLayerHierarchy:(TsumugiLayerHierarchy *)hierarchy {
	if (_port) [hierarchy setFencePort:_port];
}

// The layers' own transaction carries the change.
- (void)commit {
}

- (void)dealloc {
	if (_port) mach_port_deallocate(mach_task_self(), _port);
}

@end
