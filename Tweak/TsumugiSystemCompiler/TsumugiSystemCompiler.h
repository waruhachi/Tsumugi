#pragma once

#import <Foundation/Foundation.h>
#import <xpc/xpc.h>

#import "../../Shared/TsumugiSettings/TsumugiFolder.h"

// For processes that stay on iOS's own WebKit. Its pages start without the JIT unless the settings allow it. This works from inside the app alone.
void TsumugiLimitSystemCompiler(void);
