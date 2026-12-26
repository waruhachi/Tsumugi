#pragma once

#import <CoreFoundation/CoreFoundation.h>
#import <Foundation/Foundation.h>
#import <objc/runtime.h>

#import "TsumugiLibraries.h"

#define TSUMUGI_EXPORT __attribute__((visibility("default")))

// What Safari sends on iOS 17.7.2, read from Apple's firmware. Both library sets report it: iPhones never got the newer 17.7.12 that the arm64 set comes from.
#define TSUMUGI_REPORTED_SYSTEM @"17.7.2"
#define TSUMUGI_REPORTED_SAFARI @"17.8.1"

extern CFDictionaryRef _CFCopySystemVersionDictionary(void);
extern const CFStringRef _kCFSystemVersionProductVersionKey;

// WebKit only asks for this to name the iOS version in the user agent.
TSUMUGI_EXPORT CFDictionaryRef TsumugiCopySystemVersion(void);

void TsumugiPrepareUserAgent(void);
