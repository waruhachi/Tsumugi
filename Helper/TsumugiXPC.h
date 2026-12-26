#pragma once

#import <Foundation/Foundation.h>

// The iOS 16.5 SDK has XPC but not its header.
#if __has_include(<xpc/xpc.h>)

	#import <xpc/xpc.h>

#else

	#import <os/object.h>

OS_OBJECT_DECL(xpc_object);

typedef xpc_object_t xpc_connection_t;
typedef xpc_object_t xpc_endpoint_t;
typedef const struct _xpc_type_s *xpc_type_t;

extern const struct _xpc_type_s _xpc_type_array;
extern const struct _xpc_type_s _xpc_type_dictionary;

	#define XPC_TYPE_ARRAY (&_xpc_type_array)
	#define XPC_TYPE_DICTIONARY (&_xpc_type_dictionary)
	#define XPC_CONNECTION_MACH_SERVICE_LISTENER (1 << 0)

extern xpc_type_t xpc_get_type(xpc_object_t object);
extern int64_t xpc_int64_get_value(xpc_object_t object);

extern size_t xpc_array_get_count(xpc_object_t array);
extern const char *xpc_array_get_string(xpc_object_t array, size_t index);

extern bool xpc_dictionary_apply(xpc_object_t dictionary, bool (^applier)(const char *key, xpc_object_t value));
extern const char *xpc_dictionary_get_string(xpc_object_t dictionary, const char *key);
extern xpc_object_t xpc_dictionary_get_value(xpc_object_t dictionary, const char *key);

extern xpc_connection_t xpc_connection_create_from_endpoint(xpc_endpoint_t endpoint) OS_OBJECT_RETURNS_RETAINED;
extern xpc_connection_t xpc_connection_create_mach_service(const char *name, dispatch_queue_t queue, uint64_t flags) OS_OBJECT_RETURNS_RETAINED;
extern void xpc_connection_set_target_queue(xpc_connection_t connection, dispatch_queue_t queue);

	#if !__has_feature(objc_arc)
extern xpc_object_t xpc_retain(xpc_object_t object);
extern void xpc_release(xpc_object_t object);
	#endif

#endif
