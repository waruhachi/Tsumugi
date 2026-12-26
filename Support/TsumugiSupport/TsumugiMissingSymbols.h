#pragma once

#import <CoreVideo/CoreVideo.h>
#import <Foundation/Foundation.h>
#import <dlfcn.h>

#import "TsumugiMedia.h"
#import "TsumugiReplacements.h"

TSUMUGI_EXPORT void *TsumugiFindSymbol(void *image, const char *name);
