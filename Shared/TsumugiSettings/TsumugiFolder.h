#pragma once

#import <Foundation/Foundation.h>
#import <roothide.h>

#import "TsumugiChoicy.h"
#import "TsumugiSettings.h"

// iOS 17.7 and later already have this WebKit or a newer one.
BOOL TsumugiIsNeeded(void);

// The switch at the top of the settings. Only asked when an app starts, so an app that is open stays the way it is.
BOOL TsumugiIsEnabled(void);

// Holds the settings.
NSString *TsumugiSettingsFolder(void);

// Holds the libraries for this iOS version. There is one set for iOS 14 and 15 and one for iOS 16 and 17.
const char *TsumugiLibraryFolder(void);

// Installing keeps only the set this iOS version needs, so after an iOS update it can be missing until Tsumugi is installed again.
BOOL TsumugiHasLibraries(void);

// Why Tsumugi's WebKit can't run on an iOS version that needs it.
typedef NS_ENUM(NSInteger, TsumugiProblem) {
	TsumugiProblemNone,

	// Found at install: WebKit's own processes don't load Tsumugi. On iOS 17, Tsumugi still adds a few functions to pages.
	TsumugiProblemBlocked,
	TsumugiProblemLimited,

	TsumugiProblemMissing,
	TsumugiProblemChoicy,
	TsumugiProblemFailed,
};

// Finds everything but a failed switch, which only the app itself notices.
TsumugiProblem TsumugiFindProblem(void);
