#pragma once

#import <Foundation/Foundation.h>
#import <dispatch/dispatch.h>
#import <mach-o/dyld.h>
#import <mach-o/getsect.h>
#import <mach-o/loader.h>
#import <pthread.h>

#define TSUMUGI_EXPORT __attribute__((visibility("default")))

typedef struct {
	uint32_t platform;
	uint32_t version;
} TsumugiBuildVersion;

extern bool dyld_program_sdk_at_least(TsumugiBuildVersion version);
extern uint32_t dyld_get_program_sdk_version(void);
extern int pthread_key_init_np(int key, void (*destructor)(void *));

TSUMUGI_EXPORT bool TsumugiProgramSDKAtLeast(TsumugiBuildVersion version);
TSUMUGI_EXPORT DISPATCH_RETURNS_RETAINED dispatch_data_t TsumugiDispatchData(const void *buffer, size_t size, dispatch_queue_t queue, dispatch_block_t destructor);
TSUMUGI_EXPORT int TsumugiThreadKeyInit(int key, void (*destructor)(void *));
