#pragma once

#import <Foundation/Foundation.h>
#import <dlfcn.h>
#import <ptrauth.h>
#import <substrate.h>

#import "../../Shared/TsumugiSettings/TsumugiFolder.h"
#import "../../Shared/TsumugiSwitch/TsumugiReport.h"
#import "../../Shared/TsumugiSwitch/TsumugiSwitch.h"

extern void MSHookMemory(void *target, const void *data, size_t size);

void TsumugiSwitchFunctions(void);
