# How Tsumugi works

Apple's WebKit is a set of libraries that iOS keeps in one large file, the shared cache. Tsumugi takes the WebKit libraries out of the iOS 17.7 cache, changes them so they load as ordinary files on older versions, and gives them new names so they can sit next to iOS's own.

## Library sets

The package holds two sets, `14` for iOS 14 and 15 and `16` for iOS 16 and 17. Installing keeps the one your iOS version needs and deletes the other. Each set is built for arm64 and arm64e.

## Which processes change

- Safari and the Safari page that apps open use the new libraries from the start.
- An installed app keeps iOS's WebKit until it first uses a WebKit class. The new libraries are loaded then, and the class is switched over.
- WebKit's page, network and graphics processes follow the app that started them. `TsumugiHelper` loads the matching library there.
- App extensions, Apple's other apps and the jailbreak's own apps are left alone.

## What websites are told

WebKit puts the iOS version in the user agent, and Safari adds its own version. Tsumugi reports iOS 17.7.2 and Safari 17.8.1, which is what an iPhone or iPad on iOS 17.7.2 sends. Every device reports the same pair, because iPhones never got the newer 17.7.12 that some of the libraries come from. An app that sets its own user agent keeps it.

## Folders

| Folder | What's in it |
| --- | --- |
| `Tweak` | Decides which apps change, and starts the switch |
| `Helper` | Loads the libraries in WebKit's own processes |
| `Shared` | The switching code and the settings, used by several parts |
| `Support` | The libraries that fill in what an older iOS lacks |
| `Preferences` | The settings page |
| `SettingsTool` | Saves the settings as root |
| `CheckTool` | Checks at install whether an iOS 17 jailbreak can load tweaks where WebKit draws pages |
| `scripts/converter` | Changes Apple's libraries |
| `tests` | Pages and small programs that check the result |
