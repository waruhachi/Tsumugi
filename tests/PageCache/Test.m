#import <assert.h>

#import "CacheCompatibility.m"
static unsigned writes, reads;
static const TSCacheAPI *orig;
static void systemWrite(id p, bool enabled) {
	writes++;
	orig->write((__bridge const void *)p, enabled);
}
static bool systemRead(id p) {
	reads++;
	return orig->read((__bridge const void *)p);
}
int main(int argc, char **argv) {
	@autoreleasepool {
		assert(argc == 3);
		void *a = dlopen(argv[1], RTLD_LOCAL | RTLD_NOW);
		void *b = dlopen(argv[2], RTLD_LOCAL | RTLD_NOW);
		assert(a && b);
		// Both images intentionally declare WKPreferences. Class identity must win over name.
		assert(!resolveCachePair(argv[1], argv[1]));
		assert(!resolveCachePair(NULL, argv[1]));
		assert(resolveCachePair(argv[2], argv[1]));
		assert(endpoints.current.owner != endpoints.system.owner);
		orig = &endpoints.system;
		originalSetter = systemWrite;
		originalGetter = systemRead;
		id x = [[endpoints.system.owner alloc] init];
		id y = [[endpoints.current.owner alloc] init];
		assert(TSCacheOwner(&endpoints, (__bridge const void *)x) == orig);
		assert(TSCacheOwner(&endpoints, (__bridge const void *)y) == &endpoints.current);
		assert(TSCacheOwner(&endpoints, NULL) == NULL);
		assert(TSCacheOwner(&endpoints, (__bridge const void *)[NSObject new]) == NULL);
		for (unsigned i = 0; i < 10000; i++) {
			bool v = i % 2;
			setCache(x, v);
			setCache(y, !v);
			assert(getCache(x) == v && getCache(y) == !v);
		}
		assert(writes == 10000 && reads == 10000);
		puts("PASS 10000 old + 10000 current pairs, missing and duplicate library rejected");
	}
}
