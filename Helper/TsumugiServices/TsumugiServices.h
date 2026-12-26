#pragma once

#import <Foundation/Foundation.h>
#import <mach/mach.h>

#import "../TsumugiXPC.h"

extern kern_return_t bootstrap_look_up(mach_port_t bootstrap, const char *name, mach_port_t *service);
extern kern_return_t bootstrap_look_up2(mach_port_t bootstrap, const char *name, mach_port_t *service, pid_t target, uint64_t flags);
extern kern_return_t bootstrap_look_up3(mach_port_t bootstrap, const char *name, mach_port_t *service, pid_t target, const uuid_t instance, uint64_t flags);
extern long long sandbox_extension_consume(const char *token);
extern mach_port_t xpc_dictionary_copy_mach_send(xpc_object_t dictionary, const char *key);
extern xpc_endpoint_t xpc_endpoint_create_mach_port_4sim(mach_port_t port);

void TsumugiUseServices(xpc_object_t bootstrap);
