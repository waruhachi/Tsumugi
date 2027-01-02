#pragma once

#import <ControlCenterUIKit/CCUIContentModule-Protocol.h>

#import "TsumugiControlCenterViewController.h"

// A tap turns Tsumugi on or off. Holding it opens the other settings.
@interface TsumugiControlCenterModule : NSObject <CCUIContentModule>
@end
