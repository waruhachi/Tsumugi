#import <Foundation/Foundation.h>
#include <dlfcn.h>
#include <mach-o/dyld.h>
#import <objc/runtime.h>
#include <os/log.h>
#include <stdatomic.h>
#include <stdbool.h>
#include <stdlib.h>
#include <string.h>
typedef void (*CacheSetter)(id, bool);
typedef bool (*CacheGetter)(id);
typedef void (*InstallFunction)(void *, void *, void **);
static CacheSetter originalSetter;
static CacheGetter originalGetter;
static atomic_flag loggedSet = ATOMIC_FLAG_INIT, loggedGet = ATOMIC_FLAG_INIT;

static bool supportedEngine(void) {
	const char *v = getenv("TSUMUGI_WEBKIT");
	return v && !strcmp(v, "17.7");
}

// The Objective-C page cache accessors are Mac-only in WebKit 7618.
// On iOS, call the C export belonging to the object's WebKit image.
static const char *preferenceImage(id prefs) {
	if (!prefs || !supportedEngine()) return NULL;
	for (Class c = object_getClass(prefs); c; c = class_getSuperclass(c)) {
		if (strcmp(class_getName(c), "WKPreferences")) continue;
		const char *path = class_getImageName(c);
		const char *leaf = path ? strrchr(path, '/') : NULL;
		return leaf && !strcmp(leaf + 1, "TsumugiWebKit.dylib") ? path : NULL;
	}
	return NULL;
}

#import "CacheOwner.h"

static void setCache(id prefs, bool enabled) {
	const void *ptr = (__bridge const void *)prefs;
	const TSCacheAPI *owner = cacheOwner(ptr);
	if (owner == &endpoints.current) {
		owner->write(ptr, enabled);
		if (!atomic_flag_test_and_set(&loggedSet)) os_log(OS_LOG_DEFAULT, "Tsumugi page cache: new setter completed");
	} else if (owner == &endpoints.system || (prefs && !preferenceImage(prefs))) {
		originalSetter(prefs, enabled);
	} else os_log_error(OS_LOG_DEFAULT, "Tsumugi page cache: unexpected owner");
}

static bool getCache(id prefs) {
	const void *ptr = (__bridge const void *)prefs;
	const TSCacheAPI *owner = cacheOwner(ptr);
	if (owner == &endpoints.current) {
		bool value = owner->read(ptr);
		if (!atomic_flag_test_and_set(&loggedGet)) os_log(OS_LOG_DEFAULT, "Tsumugi page cache: new getter completed");
		return value;
	}
	if (owner == &endpoints.system || (prefs && !preferenceImage(prefs))) { return originalGetter(prefs); }
	os_log_error(OS_LOG_DEFAULT, "Tsumugi page cache: unexpected owner");
	return false;
}

static void enableCacheCompatibility(void) {
	if (originalSetter || !supportedEngine()) return;
	InstallFunction install = (InstallFunction)dlsym(RTLD_DEFAULT, "MSHookFunction");
	if (!install) {
		os_log(OS_LOG_DEFAULT, "Tsumugi page cache: missing runtime API");
		return;
	}
	const char *path = "/System/Library/Frameworks/WebKit.framework/WebKit";
	void *system = dlopen(path, RTLD_FIRST | RTLD_LAZY | RTLD_NOLOAD);
	if (!system) {
		os_log(OS_LOG_DEFAULT, "Tsumugi page cache: system WebKit inactive");
		return;
	}
	void *setter = dlsym(system, "WKPreferencesSetPageCacheEnabled");
	void *getter = dlsym(system, "WKPreferencesGetPageCacheEnabled");
	Dl_info a = {0}, b = {0};
	dlclose(system);  // The system framework is already loaded by the app.
	if (!setter || !getter || !dladdr(setter, &a) || !dladdr(getter, &b) ||
		!a.dli_fname || !b.dli_fname || strcmp(a.dli_fname, path) || strcmp(b.dli_fname, path)) return;
	install(setter, (void *)setCache, (void **)&originalSetter);
	if (!originalSetter) return;
	install(getter, (void *)getCache, (void **)&originalGetter);
	if (originalGetter) os_log(OS_LOG_DEFAULT, "Tsumugi page cache: compatibility ready");
}

// Reached only after the ordinary-app switch succeeds. The existing loader
// handles app selection, version, fallback mode and the enabled setting.
void TsumugiStartCacheCompatibility(void) {
	NSOperatingSystemVersion v = NSProcessInfo.processInfo.operatingSystemVersion;
	if (v.majorVersion != 16 || v.minorVersion != 2 || !supportedEngine()) return;
	// An older per-app component may already own the two calls.
	for (uint32_t i = 0; i < _dyld_image_count(); i++) {
		const char *name = _dyld_get_image_name(i);
		if (name && [@(name).lastPathComponent isEqualToString:@"TsumugiPageCache.dylib"]) return;
	}
	static dispatch_once_t once;
	dispatch_once(&once, ^{ enableCacheCompatibility(); });
}
