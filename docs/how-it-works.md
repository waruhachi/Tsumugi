# How Tsumugi works

Apple's WebKit is a set of libraries that iOS keeps in one large file, the shared cache. Tsumugi takes the WebKit libraries out of the iOS 17.7 cache, changes them so they load as ordinary files on older versions, and gives them new names so they can sit next to iOS's own.

The JavaScript engine is the exception. Tsumugi builds it from WebKit's public source, so later fixes can go straight into it.

## Library sets

The package holds two sets, `14` for iOS 14 and 15 and `16` for iOS 16 and 17. Installing keeps the one your iOS version needs and deletes the other. Each set is built for arm64 and arm64e.

## Which processes change

- Safari, the Safari page that apps open and the sign-in page of a Wi-Fi network use the new libraries from the start. iOS shows websites on the Home Screen with that same Safari page, so they are included.
- Every other app, installed or built in, keeps iOS's WebKit until it first uses a WebKit class. The new libraries are loaded then, and the class is switched over. If that fails, the app stays on iOS's WebKit, without its JIT.
- `TsumugiKind` holds a list of Apple's apps that nobody can do without, such as SpringBoard, Settings, Phone and the passcode prompts. Tsumugi does nothing in them, in programs outside the normal app folders, or in the jailbreak's own apps. The tweak is still loaded there, because its filter can't leave out single apps, and it stops before it changes anything.
- Other tweaks may already have changed iOS's WebKit classes by then. Tsumugi makes the same changes to the new classes. It leaves a change out when it can't find where the tweak keeps the original method, because the new class would then run iOS's old code.
- Some apps change WebKit's settings with hidden C functions. iOS's own can't work with the new objects, so the ones for eight settings, such as JavaScript and the page cache, pass the call on to the new libraries.
- WebKit's page, network and graphics processes follow the app that started them. `TsumugiHelper` loads the matching library there.
- WebKit from iOS 17 starts pages in Lockdown Mode with a page process of their own, which iOS 14 and 15 don't have. Tsumugi uses the normal one for them.
- On iOS 16.4 to 17.3, the part of iOS that handles notifications from websites on the Home Screen only understands an older WebKit. `TsumugiSupport` translates the messages between the two. iOS may stop such a website before it has shown its notification, so `TsumugiMessages` asks for up to 20 seconds more when one starts.
- App extensions keep iOS's WebKit. Its JIT is off there unless the settings allow it: `TsumugiSystemCompiler` adds WebKit's own switch for that to the message that starts a page's process.
- On iOS 17, a jailbreak that can't load tweaks into WebKit's graphics process can't run the new libraries. The installer finds that out and writes the file `Blocked`. The same apps then keep iOS's WebKit, without its JIT, and `TsumugiFallback` puts `Fallback.js` into their pages. It adds functions that older versions of iOS 17 lack.
- An app looks at the Enable switch only when it starts. An app that is open keeps the WebKit it has until you close it.

## Settings and page processes

The settings are one file that only root can change. An app reads it and decides for every page what its scripts may do: which JIT, WebAssembly, WebGL, voice calls and video calls. It passes that on when it starts the page's process. The process checks it against the file, never takes more than the file allows anywhere, and keeps it until it ends.

- A page whose settings differ from those of the process it would get is given a new process, also in the middle of a redirect.
- When a setting changes, pages on screen load again in a new process. Pages in other tabs do that when you open them.
- A page that can still reach the window that opened it stays with it, but only if the shared process may do no more than the page.
- Service workers and shared workers belong to a whole domain, so they get what the strictest page of that domain may do.

Voice and video calls are held back inside the page's process:

- Without voice calls, the page gets no microphone or speech recognition, and nothing decodes or sends sound in a call. Pictures still work.
- Without video calls, the page gets no camera, and nothing decodes or sends pictures in a call. Sound still works.
- Without both, pages have no `RTCPeerConnection`.

The page still offers its usual formats, because browsers give up on a whole call when one part of it has none they know. So the other side may send sound or pictures that are then thrown away.

## What websites are told

WebKit puts the iOS version in the user agent, and Safari adds its own version. Tsumugi reports iOS 17.7.2 and Safari 17.8.1, which is what an iPhone or iPad on iOS 17.7.2 sends. Every device reports the same pair, because iPhones never got the newer 17.7.12 that some of the libraries come from. An app that sets its own user agent keeps it.

The settings show the user agent in three parts: `Mozilla/5.0 (Device) Engine Browser`. You can change each part, or paste a complete user agent into one of the three fields to fill all of them. It has to have the same form, so one like `curl/8.0` can't be used. Clearing a field brings its standard text back.

The request header and `navigator.userAgent` have what you set. `navigator.appVersion` comes from the same parts, with Firefox's short form for Firefox. The platform fits the device and the vendor fits the browser until you change those too. Frames and workers are told the same as the page.

`Version` and `Safari` in the Browser field are only sent by Safari, by the Safari pages that apps open and by websites on the Home Screen. In other apps, a part you didn't change stays the app's own, so a new device alone doesn't make an app look like Safari. If an app gives its web views different names, Tsumugi may use the name of the wrong one.

A rule that changes one of the three parts stores all three and leaves out the main page's platform and vendor, so two browsers don't get mixed.

## Folders

| Folder | What's in it |
| --- | --- |
| `Tweak` | Decides which apps change, and starts the switch |
| `Helper` | Loads the libraries in WebKit's own processes |
| `Shared` | The switching code and the settings, used by several parts |
| `Support` | The libraries that fill in what an older iOS lacks |
| `Preferences` | The settings page |
| `ControlCenter` | The button for Control Center |
| `SettingsTool` | Saves the settings as root |
| `CheckTool` | Checks at install whether an iOS 17 jailbreak can load tweaks where WebKit draws pages |
| `scripts/converter` | Changes Apple's libraries |
| `scripts/fixes` | Puts later security fixes into them |
| `scripts/engine` | Builds the JavaScript engine with its later fixes |
| `tests` | Pages and small programs that check the result |
