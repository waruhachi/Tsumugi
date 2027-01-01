#pragma once

#import <Foundation/Foundation.h>
#import <mach-o/dyld.h>

#import "../../Shared/TsumugiSettings/TsumugiFolder.h"

// Written out here because WebKit's own header would make every app load WebKit.
@interface WKUserScript : NSObject
// A time of 0 is before the page's own scripts.
- (instancetype)initWithSource:(NSString *)source injectionTime:(NSInteger)time forMainFrameOnly:(BOOL)mainFrameOnly;
@end

@interface WKContentWorld : NSObject
+ (WKContentWorld *)pageWorld;
@end

@interface WKUserContentController : NSObject
- (void)addUserScript:(WKUserScript *)script;
- (void)removeAllUserScripts;
- (void)_removeAllUserScriptsAssociatedWithContentWorld:(WKContentWorld *)world;
@end

// For iOS 17 while our WebKit can't run there. Keeps iOS's own and gives its pages the functions they need most, which works from inside the app alone.
void TsumugiStartFallback(void);
