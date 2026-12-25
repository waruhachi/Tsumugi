#pragma once

#import <CoreFoundation/CoreFoundation.h>
#import <Foundation/Foundation.h>
#import <dlfcn.h>
#import <mach-o/dyld.h>
#import <mach-o/getsect.h>
#import <mach-o/loader.h>
#import <mach-o/nlist.h>
#import <mach/mach.h>
#import <ptrauth.h>

typedef struct mach_header_64 TsumugiHeader;

void *TsumugiStrip(void *pointer);
void TsumugiWrite(void **slot, void *value);

const TsumugiHeader *TsumugiFindImage(const char *path);
const TsumugiHeader *TsumugiExecutable(void);
void **TsumugiSection(const TsumugiHeader *header, const char *section, unsigned long *count);
BOOL TsumugiIsLinked(const TsumugiHeader *header, NSArray<NSString *> *libraries);

// Points every use of an imported function in one image at the replacement. For functions too short to hook.
BOOL TsumugiRebind(const TsumugiHeader *header, const char *symbol, void *replacement);
