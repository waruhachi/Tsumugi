#pragma once

#import <Foundation/Foundation.h>
#import <dlfcn.h>

#import "../Settings/TsumugiFolder.h"

int sandbox_check(pid_t process, const char *operation, int type, ...);
