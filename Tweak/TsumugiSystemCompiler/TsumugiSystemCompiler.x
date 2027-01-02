#import "TsumugiSystemCompiler.h"

// Only this service may be told. Before iOS 17, WebKit's other processes end themselves when they are.
static BOOL TsumugiStartsPage(xpc_object_t message) {
	if (!message || xpc_get_type(message) != XPC_TYPE_DICTIONARY) return NO;

	const char *service = xpc_dictionary_get_string(message, "service-name");
	const char *name = xpc_dictionary_get_string(message, "message-name");
	return service && name && !strcmp(service, "com.apple.WebKit.WebContent") && !strcmp(name, "bootstrap");
}

%group TsumugiSystemCompiler

// WebKit has its own switch for this in the message that starts a page's process. Hooking the message also covers apps that load WebKit late.
%hookf(void, xpc_connection_send_message_with_reply, xpc_connection_t connection, xpc_object_t message, dispatch_queue_t queue, xpc_handler_t handler) {
	if (TsumugiStartsPage(message) && !TsumugiSettingIsOn(TsumugiReadSettings(TsumugiSettingsFolder()), TSUMUGI_SETTING_SYSTEM_COMPILER)) xpc_dictionary_set_bool(message, "disable-jit", true);

	%orig;
}

%end

void TsumugiLimitSystemCompiler(void) {
	%init(TsumugiSystemCompiler);
}
