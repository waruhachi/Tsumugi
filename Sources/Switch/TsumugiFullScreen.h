#pragma once

#import <Foundation/Foundation.h>
#import <dlfcn.h>

#import "../Settings/TsumugiFolder.h"
#import "TsumugiReport.h"

@interface WKLayerHostView : NSObject
- (void)setContextID:(uint32_t)context;
@end

// Call once our WebKit is loaded.
void TsumugiShowFullScreenVideo(void);
