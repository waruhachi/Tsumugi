#pragma once

#import <CoreFoundation/CoreFoundation.h>
#import <Foundation/Foundation.h>
#import <dlfcn.h>
#import <mach-o/dyld.h>
#import <mach-o/getsect.h>
#import <objc/runtime.h>
#import <xpc/xpc.h>

#import "../../Shared/TsumugiSettings/TsumugiSettings.h"
#import "TsumugiMedia.h"
#import "TsumugiMissingMethods.h"
#import "TsumugiPreferences.h"
#import "TsumugiUserAgent.h"

#define TSUMUGI_EXPORT __attribute__((visibility("default")))

extern CFBundleRef CFBundleGetBundleWithIdentifier(CFStringRef identifier);
extern void xpc_connection_set_bootstrap(xpc_connection_t connection, xpc_object_t bootstrap);
extern void _CFBundleSetupXPCBootstrap(xpc_object_t bootstrap);

NSString *TsumugiSiblingPath(NSString *name);

// What the user chose, read once from the folder above this library.
NSDictionary<NSString *, id> *TsumugiCurrentSettings(void);

TSUMUGI_EXPORT void *TsumugiOpenLibrary(const char *path, int mode);
TSUMUGI_EXPORT void *TsumugiBundleFunction(CFBundleRef bundle, CFStringRef name);
TSUMUGI_EXPORT CFStringRef TsumugiLocalizedString(CFBundleRef bundle, CFStringRef key, CFStringRef value, CFStringRef table);
TSUMUGI_EXPORT bool TsumugiDictionaryBool(xpc_object_t dictionary, const char *key);
TSUMUGI_EXPORT void TsumugiSetBootstrap(xpc_connection_t connection, xpc_object_t bootstrap);
xpc_connection_t TsumugiCreateHelperConnection(NSString *service);
