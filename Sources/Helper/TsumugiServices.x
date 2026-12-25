#import "TsumugiServices.h"

static xpc_object_t handedOver;

static mach_port_t TsumugiService(const char *name) {
	return name ? xpc_dictionary_copy_mach_send(handedOver, name) : MACH_PORT_NULL;
}

%group TsumugiServices

%hookf(kern_return_t, bootstrap_look_up, mach_port_t bootstrap, const char *name, mach_port_t *service) {
	mach_port_t port = TsumugiService(name);
	if (!port) return %orig;

	*service = port;
	return KERN_SUCCESS;
}

%hookf(kern_return_t, bootstrap_look_up2, mach_port_t bootstrap, const char *name, mach_port_t *service, pid_t target, uint64_t flags) {
	mach_port_t port = TsumugiService(name);
	if (!port) return %orig;

	*service = port;
	return KERN_SUCCESS;
}

%hookf(kern_return_t, bootstrap_look_up3, mach_port_t bootstrap, const char *name, mach_port_t *service, pid_t target, const uuid_t instance, uint64_t flags) {
	mach_port_t port = TsumugiService(name);
	if (!port) return %orig;

	*service = port;
	return KERN_SUCCESS;
}

%hookf(xpc_connection_t, xpc_connection_create_mach_service, const char *name, dispatch_queue_t queue, uint64_t flags) {
	mach_port_t port = flags & XPC_CONNECTION_MACH_SERVICE_LISTENER ? MACH_PORT_NULL : TsumugiService(name);
	if (!port) return %orig;

	xpc_endpoint_t endpoint = xpc_endpoint_create_mach_port_4sim(port);
	xpc_connection_t connection = xpc_connection_create_from_endpoint(endpoint);
	xpc_release(endpoint);
	if (queue) xpc_connection_set_target_queue(connection, queue);

	return connection;
}

%end

void TsumugiUseServices(xpc_object_t bootstrap) {
	xpc_object_t tokens = xpc_dictionary_get_value(bootstrap, "TsumugiGraphics");
	size_t count = tokens && xpc_get_type(tokens) == XPC_TYPE_ARRAY ? xpc_array_get_count(tokens) : 0;
	for (size_t index = 0; index < count; index++) sandbox_extension_consume(xpc_array_get_string(tokens, index));

	xpc_object_t services = xpc_dictionary_get_value(bootstrap, "TsumugiServices");
	if (!services || xpc_get_type(services) != XPC_TYPE_DICTIONARY) return;

	handedOver = xpc_retain(services);
	%init(TsumugiServices);
}
