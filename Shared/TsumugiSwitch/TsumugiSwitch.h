#pragma once

#import <Foundation/Foundation.h>
#import <dlfcn.h>
#import <objc/runtime.h>

#import "TsumugiClasses.h"
#import "TsumugiFirstUse.h"
#import "TsumugiForms.h"
#import "TsumugiReport.h"
#import "TsumugiShortFunctions.h"

#define TSUMUGI_WEBKIT @"/System/Library/Frameworks/WebKit.framework/WebKit"
#define TSUMUGI_JAVASCRIPTCORE @"/System/Library/Frameworks/JavaScriptCore.framework/JavaScriptCore"

@class WKSecurityOrigin, WKWebView, _WKFrameHandle;

@interface WKFrameInfo : NSObject
@property (nonatomic, readonly, getter=isMainFrame) BOOL mainFrame;
@property (nonatomic, readonly, copy) NSURLRequest *request;
@property (nonatomic, readonly) WKSecurityOrigin *securityOrigin;
@property (nonatomic, readonly) WKWebView *webView;
@property (nonatomic, readonly, copy) _WKFrameHandle *_handle;
@property (nonatomic, readonly, copy) _WKFrameHandle *_parentFrameHandle;
@end

@interface _WKFrameTreeNode : NSObject
@property (nonatomic, readonly, copy) WKFrameInfo *info;
@end

// For functions that return or branch within their first four instructions, which is too soon for a hook. They branch to a longer one in the same library that nothing uses, and that one is hooked. "original" gets a copy of the short function, because Substitute ends the app when it is asked for one. It can be NULL.
BOOL TsumugiHookShortFunction(void *target, void *stand, void *replacement, void **original);

// "found" runs once, just before the first library that uses one of the frameworks is switched.
BOOL TsumugiSwitchStart(const char *directory, NSArray<NSString *> *frameworks, void (^found)(void));

// The same, but nothing is loaded or switched until one of the framework's classes is used. Then one of the two blocks runs: "kept" when the process stays on iOS's framework.
void TsumugiSwitchOnFirstUse(const char *directory, NSString *framework, void (^switched)(void), void (^kept)(void));
