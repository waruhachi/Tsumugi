#pragma once

#import <Foundation/Foundation.h>
#import <dlfcn.h>
#import <substrate.h>

#import "../../Shared/TsumugiSettings/TsumugiFolder.h"
#import "../../Shared/TsumugiSwitch/TsumugiReport.h"
#import "../../Shared/TsumugiSwitch/TsumugiSwitch.h"

// Call once the classes are switched.
void TsumugiSwitchPreferenceFunctions(void);
