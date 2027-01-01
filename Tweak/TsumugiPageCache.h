#pragma once
#import <Foundation/Foundation.h>
#import <dlfcn.h>
#import <objc/runtime.h>
#import <stdbool.h>

// Only the two C functions with the WKPreferencesRef/bool contract.
// Keep the original ABI and never ask a preference object to send a message.
typedef void (*TSCacheWrite)(const void *, bool);
typedef bool (*TSCacheRead)(const void *);
typedef struct {
	Class owner;
	TSCacheWrite write;
	TSCacheRead read;
} TSCacheAPI;
typedef struct {
	TSCacheAPI system;
	TSCacheAPI current;
} TSCachePair;

static inline bool TSCachePairValid(TSCachePair p) {
	return p.system.owner && p.current.owner && p.system.owner != p.current.owner && p.system.write && p.current.write && p.system.write != p.current.write && p.system.read && p.current.read && p.system.read != p.current.read;
}

static inline const TSCacheAPI *TSCacheOwner(const TSCachePair *p, const void *preferences) {
	if (!preferences) return NULL;
	for (Class c = object_getClass((__bridge id)preferences); c; c = class_getSuperclass(c)) {
		if (c == p->current.owner) return &p->current;
		if (c == p->system.owner) return &p->system;
	}
	return NULL;
}

static inline TSCacheAPI TSCacheResolve(void *handle) {
	TSCacheAPI api = {0};
	if (!handle) return api;
	void *cls = dlsym(handle, "OBJC_CLASS_$_WKPreferences");
	void *set = dlsym(handle, "WKPreferencesSetPageCacheEnabled");
	void *get = dlsym(handle, "WKPreferencesGetPageCacheEnabled");
	Dl_info a, b, c;
	if (!cls || !set || !get || !dladdr(cls, &a) || !dladdr(set, &b) || !dladdr(get, &c) || !a.dli_fbase || a.dli_fbase != b.dli_fbase || a.dli_fbase != c.dli_fbase) return api;
	api.owner = (__bridge Class)cls;
	api.write = (TSCacheWrite)set;
	api.read = (TSCacheRead)get;
	return api;
}
