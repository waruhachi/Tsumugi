#pragma once

#import <Foundation/Foundation.h>
#import <dlfcn.h>
#import <mach-o/dyld.h>

#import "../Shared/TsumugiSettings/TsumugiSettings.h"

#define TSUMUGI_CHECK_PATH @"/usr/libexec/tsumugi/com.apple.WebKit.GPU"

// The installer reads these. Anything else, such as a crash, counts as untested.
typedef NS_ENUM(int, TsumugiCheckResult) {
	TsumugiCheckLoads = 0,
	TsumugiCheckUntested = 2,
	TsumugiCheckRefused = 3,
};

int sandbox_check(pid_t process, const char *operation, int type, ...);
