# Tsumugi

Tsumugi gives Safari and the web views in your apps the WebKit from iOS 17.7, on jailbroken devices with iOS 14.0 to 17.6. Newer websites work, and apps need no changes.

## Which package to install

| Jailbreak | Package |
| --- | --- |
| Rootful | `iphoneos-arm` |
| Rootless | `iphoneos-arm64` |
| RootHide | `iphoneos-arm64e` |

It needs PreferenceLoader and a tweak loader such as ElleKit or Substrate. Respring after installing. Tsumugi takes about 220 MB, but installing needs 450 MB free. If you update from iOS 15 or older to iOS 16 or newer, install it again.

### Where it has run

| iOS | Tested on |
| --- | --- |
| 14.8 | iPad (6th generation), rootful |
| 15 | not yet |
| 16.3.1 | iPhone 13, RootHide |
| 16.7.16 | iPhone 8, rootless |
| 17.0 to 17.6 | not yet |

On iOS 17, WebKit draws pages in a separate process, and some jailbreaks can't load tweaks there. The package checks this when you install it. If your jailbreak can't, Tsumugi stays off and its settings page says so.

## What it changes

- Safari, the Safari sheet that apps open, and web views in installed apps.
- An app keeps iOS's WebKit until it first uses a web view. The new libraries are only loaded then.
- App extensions, Apple's other apps and the jailbreak's own apps, including your package manager, keep iOS's WebKit.

## Settings

The Tsumugi page in the Settings app has these:

- A main switch, and one for each app.
- The iOS version that websites are told. If you report a version newer than 17.7, sites may send code that this WebKit can't run.
- The user agent: Safari on an iPhone, iPad or Mac, or your own text.
- Switches for WebGL and for calls.
- The JavaScript JIT and WebAssembly, described below.
- A button that resets everything.

Only root and the Settings app can change them, so a web page or another app can't turn the JIT on.

## Security

Many attacks on phones start in WebKit, so Tsumugi turns some of it off.

- The JIT, which turns scripts into machine code while a page runs, is off. Most pages load about as fast, but long calculations are much slower, often around 10 times, and WebAssembly is gone, so some web games and editors won't work.
- WebGL doesn't let a page set the image size behind CVE-2025-14174, which attackers have used.
- `OffscreenCanvas` is off. WebKit has fixed several memory bugs in it since iOS 17.
- The libraries come from the last iOS 17 for each chip type: 17.7.12 for the iPhone X and older chips, and 17.7.2 for newer ones, which got no iOS 17 updates after that.

This lowers the risk but doesn't remove it. WebKit has known bugs outside the JIT that iOS 17 never got fixes for.

You can turn the JIT back on in the settings:

- **Basic** turns on the simplest compiler only. It is faster than off, and it leaves out the parts that attackers have used most.
- **Full** is as fast as iOS's own WebKit. Its known bugs were fixed only in later iOS versions, so any website you open could use them. WebAssembly needs this choice and has a switch of its own.

## Known limits

- On iOS 17, nobody has tried the camera and microphone in web pages yet. They work on iOS 14.8 and 16.
- `ManagedMediaSource` is off.
- Up to iOS 16, WebM files with Opus or Vorbis sound don't play their sound, and Web Audio can't decode them. Sites that check first, such as YouTube, use AAC.
- AVIF pictures don't show before iOS 16.
- On iPads with iOS 14, a page can't copy a frame from a streamed video into a canvas.
- On iOS 17, a video that goes full screen before any of it has loaded may stay black. Playing it first avoids that.
- Up to iOS 16, WebCodecs handles VP8 but not H.264. Ordinary H.264 video does work.
- Safari tells websites your real iOS version unless you change it. Some bot checks may ask you to tick a box, because the features they see are newer than that version.
- After a page shows a HEIC or AVIF picture, its later calls use VP8 or VP9 instead of H.264. If an H.264 call came first, HEIC and AVIF pictures that load after it are black until you close the tab.
- Up to iOS 16, page processes can reach the graphics and playback services that iOS normally keeps for another process.

## Building

You need Theos, `uv` and these files in `Inputs/`. They are Apple's, so they aren't in the repository.

- `WebKit-arm64/` and `WebKit-arm64e/`: the shared caches from iPadOS 17.7.12 (21H472, iPad7,5) and iOS 17.7.2 (21H221, iPhone11,8). 17.7.2 only comes as an update file, so `ipsw ota extract --cryptex system` takes the libraries out of it.
- `20D67-arm64e/`: the shared cache from iOS 16.3.1, used to check class sizes.
- `exports14.json` and `exports16.json`: which library exports each symbol on iOS 14 and 16.
- `shaders/angle.metallib`: ANGLE's Metal shaders, compiled for iOS 14.
- `resources/WebCore` and `resources/WebKit`: the files from WebCore.framework, and two from WebKit.framework and WebKitLegacy.framework, all from iOS 17.7.

Then run:

    scripts/libraries.sh        # converts the libraries
    scripts/test-first-use.sh   # checks the switching code on this Mac
    scripts/package.sh          # builds and checks all three packages

`scripts/page.sh` opens one of the pages in `Tests` on a device and prints what it found.

## License

Tsumugi's own code is under the [GNU General Public License, version 3](LICENSE). The packages also hold Apple's libraries, which that license doesn't cover. [THIRD-PARTY.md](THIRD-PARTY.md) lists them.
