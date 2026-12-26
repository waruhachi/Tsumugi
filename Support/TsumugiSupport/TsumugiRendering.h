#pragma once

#import <Foundation/Foundation.h>
#import <dlfcn.h>

#import "TsumugiLibraries.h"

NS_ASSUME_NONNULL_BEGIN

typedef struct {
	uint8_t value;
} TsumugiRenderingFlags;

TSUMUGI_EXPORT void TsumugiFinishRendering(void *page, TsumugiRenderingFlags flags);

NS_ASSUME_NONNULL_END
