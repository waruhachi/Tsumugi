#pragma once

#import <CFNetwork/CFNetwork.h>
#import <Foundation/Foundation.h>
#import <sys/stat.h>

#define TSUMUGI_FOLDER "/usr/lib/tsumugi"
#define TSUMUGI_SETTINGS_FILE @"Settings.plist"

// Sent to every app after the file changed.
#define TSUMUGI_SETTINGS_CHANGED "moe.waru.tsumugi.settings"

// Without it, apps use the WebKit that came with iOS.
#define TSUMUGI_SETTING_ENABLED @"Enabled"

#define TSUMUGI_SETTING_COMPILER @"Compiler"
#define TSUMUGI_SETTING_WEBASSEMBLY @"WebAssembly"
#define TSUMUGI_SETTING_WEBGL @"WebGL"

// The JIT of iOS's own WebKit: in app extensions, in apps that couldn't be switched, and in every app on iOS 17 while Tsumugi is limited there. The apps that Tsumugi leaves alone always have it.
#define TSUMUGI_SETTING_SYSTEM_COMPILER @"SystemCompiler"

// The voice part of calls and the microphone, and the picture part and the camera.
#define TSUMUGI_SETTING_VOICE_CALLS @"VoiceCalls"
#define TSUMUGI_SETTING_VIDEO_CALLS @"VideoCalls"

// One switch for both, in files from before 1.0.0~rc.3.
#define TSUMUGI_SETTING_CALLS @"Calls"

// Texts of the user's own. The first three are the parts of a user agent: Mozilla/5.0 (Device) Engine Browser. In a rule, an empty one stands for what this device says by itself.
#define TSUMUGI_SETTING_DEVICE @"Device"
#define TSUMUGI_SETTING_ENGINE @"Engine"
#define TSUMUGI_SETTING_BROWSER @"Browser"
#define TSUMUGI_SETTING_PLATFORM @"Platform"
#define TSUMUGI_SETTING_VENDOR @"Vendor"

// Website -> the settings that are different there. What a rule leaves out is the same as everywhere.
#define TSUMUGI_SETTING_RULES @"Rules"

// Only in a rule. Without it, a rule counts for the website and its www name, and everything it turns off is off on the names below too.
#define TSUMUGI_SETTING_SUBDOMAINS @"Subdomains"

// The values of Compiler. Without one, pages run without it. Only a rule stores Off.
#define TSUMUGI_COMPILER_OFF @"Off"
#define TSUMUGI_COMPILER_BASIC @"Basic"
#define TSUMUGI_COMPILER_FULL @"Full"

// What tsumugi-settings answers. The Settings app shows the number when saving fails.
typedef NS_ENUM(int, TsumugiAnswer) {
	TsumugiSaved = 0,
	TsumugiNotStarted = 1,
	TsumugiNotAllowed = 2,
	TsumugiNotRoot = 3,
	TsumugiNotUnderstood = 4,
	TsumugiNotWritten = 5,
};

// The settings in a folder that holds Settings.plist. Anything that isn't a file only root can change counts as no settings at all.
NSDictionary<NSString *, id> *TsumugiReadSettings(NSString *folder);

// The five texts above, and the three of them that make up the user agent.
NSArray<NSString *> *TsumugiIdentityKeys(void);
NSArray<NSString *> *TsumugiUserAgentKeys(void);

// Without a value, everything is on except WebAssembly, SystemCompiler and Subdomains.
BOOL TsumugiSettingIsOn(NSDictionary<NSString *, id> *settings, NSString *key);
NSString *TsumugiSettingText(NSDictionary<NSString *, id> *settings, NSString *key);

// YES for names like com, co.uk and github.io, where everybody can get a name below. WebKit asks the same function.
extern Boolean _CFHostIsDomainTopLevel(CFStringRef domain);

// Lowercase and without a dot at the end, such as example.com. Names with other letters are stored the way they are sent to servers. Names that many people share are refused.
BOOL TsumugiIsWebsite(NSString *name);

// Websites get the user agent in a header, so it can't hold line breaks or letters outside ASCII. The texts that only scripts see have the same limits.
BOOL TsumugiIsIdentityText(NSString *text);

// Removes everything that isn't one of the settings above or has the wrong type, so nothing else reaches the file that every app reads.
NSDictionary<NSString *, id> *TsumugiCleanSettings(NSDictionary<NSString *, id> *settings);
