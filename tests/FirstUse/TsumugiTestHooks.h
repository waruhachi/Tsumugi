#pragma once

#import <Foundation/Foundation.h>
#import <objc/runtime.h>

#import "TsumugiTestLibrary.h"

@interface WKHooked (Hooks)
- (NSString *)tweakSwapped;
@end

@interface WKHooked (Added)
- (NSString *)tweakAdded;
@end
