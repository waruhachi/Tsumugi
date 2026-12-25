#pragma once

#import <Foundation/Foundation.h>
#import <roothide.h>

#import "TsumugiSettings.h"

// iOS 17.7 and later already have this WebKit or a newer one.
BOOL TsumugiIsNeeded(void);

// Set at install when the jailbreak can't load tweaks into WebKit's GPU process, which iOS 17 draws pages in.
BOOL TsumugiIsBlocked(void);

// Holds the settings.
NSString *TsumugiSettingsFolder(void);

// Holds the libraries for this iOS version. There is one set for iOS 14 and 15 and one for iOS 16 and 17.
const char *TsumugiLibraryFolder(void);

// Installing keeps only the set this iOS version needs, so after an iOS update it can be missing until Tsumugi is installed again.
BOOL TsumugiHasLibraries(void);
