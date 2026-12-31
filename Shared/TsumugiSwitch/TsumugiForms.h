#pragma once

#import <Foundation/Foundation.h>

#import "TsumugiClasses.h"
#import "TsumugiFormObjects.h"

@interface WKWebProcessPlugInBrowserContextController : NSObject
@property (nonatomic, strong) TsumugiFormDelegate *tsumugiFormDelegate;
@end

@interface WKWebView : NSObject
@property (nonatomic, strong) TsumugiFormDelegate *tsumugiInputDelegate;
@end

// Before iOS 17, Safari's code in the page process describes a form with its own objects, and AutoFill needs them in the app. Later versions of WebKit only pass on plain values and drop the rest.
void TsumugiKeepFormObjects(void);
