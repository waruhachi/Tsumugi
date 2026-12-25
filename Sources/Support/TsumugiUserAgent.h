#pragma once

#import <CoreFoundation/CoreFoundation.h>
#import <Foundation/Foundation.h>
#import <objc/runtime.h>

#import "TsumugiLibraries.h"
#import "TsumugiPreferences.h"

#define TSUMUGI_EXPORT __attribute__((visibility("default")))

@protocol TsumugiWebView
- (NSString *)customUserAgent;
- (void)setCustomUserAgent:(NSString *)userAgent;
@end

extern CFDictionaryRef _CFCopySystemVersionDictionary(void);
extern const CFStringRef _kCFSystemVersionProductVersionKey;

// WebKit only asks for this to name the iOS version in the user agent.
TSUMUGI_EXPORT CFDictionaryRef TsumugiCopySystemVersion(void);

void TsumugiPrepareUserAgent(void);
