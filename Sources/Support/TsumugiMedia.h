#pragma once

#import <CoreVideo/CoreVideo.h>
#import <Foundation/Foundation.h>
#import <mach/mach.h>
#import <objc/runtime.h>
#import <xpc/xpc.h>

extern mach_port_t bootstrap_port;
extern kern_return_t bootstrap_look_up(mach_port_t bootstrap, const char *name, mach_port_t *service);
extern void xpc_dictionary_set_mach_send(xpc_object_t dictionary, const char *key, mach_port_t port);

extern char *sandbox_extension_issue_iokit_registry_entry_class(const char *extensionClass, const char *entryClass, uint32_t flags);

void TsumugiPrepareVideoOutput(void);

// Hands the web process what the GPU process would otherwise use.
void TsumugiAddMedia(xpc_connection_t connection, xpc_object_t bootstrap);
