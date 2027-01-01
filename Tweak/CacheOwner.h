// Each C entry must operate on a WKPreferences from its own WebKit.
// A class name alone is ambiguous when both frameworks are present.
#pragma once
#import <stdatomic.h>

#import "TsumugiPageCache.h"
static TSCachePair endpoints;
static atomic_bool published;
static bool resolveCachePair(const char *current, const char *system) {
	if (atomic_load(&published)) return true;
	if (!current || !system) return false;
	const int flags = RTLD_NOLOAD | RTLD_FIRST | RTLD_LAZY;
	void *a = dlopen(system, flags), *b = dlopen(current, flags);
	TSCachePair p = {TSCacheResolve(a), TSCacheResolve(b)};
	if (a) dlclose(a);
	if (b) dlclose(b);
	if (!TSCachePairValid(p)) return false;
	// Both images are held for the lifetime of the existing Tsumugi switch.
	static dispatch_once_t once;
	dispatch_once(&once, ^{
		endpoints = p;
		atomic_store(&published, true);
	});
	return atomic_load(&published);
}
static const TSCacheAPI *cacheOwner(const void *p) {
	if (!p) return NULL;
	if (!atomic_load(&published)) {
		const char *path = NULL;
		for (Class c = object_getClass((__bridge id)p); c; c = class_getSuperclass(c)) {
			if (strcmp(class_getName(c), "WKPreferences")) continue;
			path = class_getImageName(c);
			break;
		}
		if (!path || !strrchr(path, '/') || strcmp(strrchr(path, '/') + 1, "TsumugiWebKit.dylib")) return NULL;
		if (!resolveCachePair(path, "/System/Library/Frameworks/WebKit.framework/WebKit")) return NULL;
	}
	return TSCacheOwner(&endpoints, p);
}
