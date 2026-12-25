#pragma once

#import <Foundation/Foundation.h>
#import <dlfcn.h>
#import <ptrauth.h>
#import <substrate.h>

#import "../Settings/TsumugiFolder.h"
#import "../Switch/TsumugiReport.h"
#import "../Switch/TsumugiSwitch.h"

extern void MSHookMemory(void *target, const void *data, size_t size);

void TsumugiSwitchFunctions(void);
