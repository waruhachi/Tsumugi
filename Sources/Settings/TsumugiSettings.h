#pragma once

#import <Foundation/Foundation.h>
#import <sys/stat.h>

#define TSUMUGI_FOLDER "/usr/lib/tsumugi"
#define TSUMUGI_SETTINGS_FILE @"Settings.plist"

#define TSUMUGI_SETTING_ENABLED @"Enabled"
#define TSUMUGI_SETTING_DISABLED_APPS @"DisabledApps"
#define TSUMUGI_SETTING_COMPILER @"Compiler"
#define TSUMUGI_SETTING_WEBASSEMBLY @"WebAssembly"
#define TSUMUGI_SETTING_WEBGL @"WebGL"
#define TSUMUGI_SETTING_CALLS @"Calls"
#define TSUMUGI_SETTING_VERSION @"ReportedVersion"
#define TSUMUGI_SETTING_USER_AGENT @"UserAgent"

// The values of Compiler. Without one, pages run without it.
#define TSUMUGI_COMPILER_BASIC @"Basic"
#define TSUMUGI_COMPILER_FULL @"Full"

// The settings in a folder that holds Settings.plist. Anything that isn't a file only root can change counts as no settings at all.
NSDictionary<NSString *, id> *TsumugiReadSettings(NSString *folder);

BOOL TsumugiSettingIsOn(NSDictionary<NSString *, id> *settings, NSString *key, BOOL standard);
NSString *TsumugiSettingText(NSDictionary<NSString *, id> *settings, NSString *key);

// Removes everything that isn't one of the settings above or has the wrong type, so nothing else reaches the file that every app reads.
NSDictionary<NSString *, id> *TsumugiCleanSettings(NSDictionary<NSString *, id> *settings);

BOOL TsumugiIsVersion(NSString *text);
