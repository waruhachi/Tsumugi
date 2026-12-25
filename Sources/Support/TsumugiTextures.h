#pragma once

#import <Foundation/Foundation.h>
#import <dlfcn.h>
#import <os/lock.h>
#import <stdatomic.h>

#import "TsumugiLibraries.h"

typedef uint32_t TsumugiGLenum;

TSUMUGI_EXPORT void TsumugiPixelStorei(TsumugiGLenum name, int value);
TSUMUGI_EXPORT unsigned TsumugiDestroyContext(void *display, void *context);
TSUMUGI_EXPORT void TsumugiTexImage2D(TsumugiGLenum target, int level, int internalFormat, int width, int height, int border, TsumugiGLenum format, TsumugiGLenum type, int size, const void *pixels);
TSUMUGI_EXPORT void TsumugiTexSubImage2D(TsumugiGLenum target, int level, int x, int y, int width, int height, TsumugiGLenum format, TsumugiGLenum type, int size, const void *pixels);
TSUMUGI_EXPORT void TsumugiTexImage3D(TsumugiGLenum target, int level, int internalFormat, int width, int height, int depth, int border, TsumugiGLenum format, TsumugiGLenum type, int size, const void *pixels);
TSUMUGI_EXPORT void TsumugiTexSubImage3D(TsumugiGLenum target, int level, int x, int y, int z, int width, int height, int depth, TsumugiGLenum format, TsumugiGLenum type, int size, const void *pixels);
