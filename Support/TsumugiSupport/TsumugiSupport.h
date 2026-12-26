#pragma once

#include <malloc/malloc.h>
#include <new>
#include <stdarg.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>

#define TSUMUGI_EXPORT_AS(name) __asm__(name) __attribute__((visibility("default")))

extern "C" {

__attribute__((visibility("default"))) void *malloc_type_malloc(size_t size, uint64_t type);
__attribute__((visibility("default"))) void *malloc_type_calloc(size_t count, size_t size, uint64_t type);
__attribute__((visibility("default"))) void *malloc_type_realloc(void *pointer, size_t size, uint64_t type);
__attribute__((visibility("default"))) int malloc_type_posix_memalign(void **pointer, size_t alignment, size_t size, uint64_t type);
__attribute__((visibility("default"))) void *malloc_type_zone_malloc(malloc_zone_t *zone, size_t size, uint64_t type);
__attribute__((visibility("default"))) void *malloc_type_zone_realloc(malloc_zone_t *zone, void *pointer, size_t size, uint64_t type);
__attribute__((visibility("default"))) void *malloc_type_zone_memalign(malloc_zone_t *zone, size_t alignment, size_t size, uint64_t type);

void *TsumugiTypedNew(size_t size, unsigned long long type) TSUMUGI_EXPORT_AS("__ZnwmSt19__type_descriptor_t");
void *TsumugiTypedNewArray(size_t size, unsigned long long type) TSUMUGI_EXPORT_AS("__ZnamSt19__type_descriptor_t");
void TsumugiVerboseAbort(const char *format, ...) TSUMUGI_EXPORT_AS("__ZNSt3__122__libcpp_verbose_abortEPKcz");
}
