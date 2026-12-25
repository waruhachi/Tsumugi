#pragma once

#import <Foundation/Foundation.h>
#import <fcntl.h>
#import <spawn.h>
#import <sys/wait.h>
#import <unistd.h>

#import "../../Sources/Settings/TsumugiFolder.h"

// The settings live in a file that only root can change, so saving goes through tsumugi-settings.
NSDictionary<NSString *, id> *TsumugiStoredSettings(void);

// A value of nil goes back to the standard one.
BOOL TsumugiStore(NSString *key, id value);

BOOL TsumugiResetStore(void);
