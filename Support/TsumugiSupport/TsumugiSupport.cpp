#include "TsumugiSupport.h"

extern "C" {

void *malloc_type_malloc(size_t size, uint64_t) {
    return malloc(size);
}

void *malloc_type_calloc(size_t count, size_t size, uint64_t) {
    return calloc(count, size);
}

void *malloc_type_realloc(void *pointer, size_t size, uint64_t) {
    return realloc(pointer, size);
}

int malloc_type_posix_memalign(void **pointer, size_t alignment, size_t size, uint64_t) {
    return posix_memalign(pointer, alignment, size);
}

void *malloc_type_zone_malloc(malloc_zone_t *zone, size_t size, uint64_t) {
    return malloc_zone_malloc(zone, size);
}

void *malloc_type_zone_realloc(malloc_zone_t *zone, void *pointer, size_t size, uint64_t) {
    return malloc_zone_realloc(zone, pointer, size);
}

void *malloc_type_zone_memalign(malloc_zone_t *zone, size_t alignment, size_t size, uint64_t) {
    return malloc_zone_memalign(zone, alignment, size);
}

void *TsumugiTypedNew(size_t size, unsigned long long) {
    return ::operator new(size);
}

void *TsumugiTypedNewArray(size_t size, unsigned long long) {
    return ::operator new[](size);
}

void TsumugiVerboseAbort(const char *format, ...) {
#if DEBUG
    va_list arguments;
    va_start(arguments, format);
    vfprintf(stderr, format, arguments);
    va_end(arguments);
#endif

    abort();
}

}
