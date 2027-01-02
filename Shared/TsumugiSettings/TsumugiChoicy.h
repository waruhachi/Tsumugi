#pragma once

#import <Foundation/Foundation.h>
#import <roothide.h>

// Choicy can keep tweaks out of single processes. If only the app used Tsumugi's WebKit, its page processes would crash and every page would load again without end.
BOOL TsumugiIsDeniedByChoicy(void);
