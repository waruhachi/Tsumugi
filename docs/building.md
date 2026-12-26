# Building

You need [this fork of Theos](https://github.com/waruhachi/theos), which has RootHide support and the XPC headers, [uv](https://docs.astral.sh/uv/) and these files in `Inputs/`. They are Apple's, so they aren't in the repository.

- `WebKit-arm64/` and `WebKit-arm64e/`: the shared caches from iPadOS 17.7.12 (21H472, iPad7,5) and iOS 17.7.2 (21H221, iPhone11,8). 17.7.2 only comes as an update file, so `ipsw ota extract --cryptex system` takes the libraries out of it.
- `20D67-arm64e/`: the shared cache from iOS 16.3.1, used to check class sizes.
- `exports14.json` and `exports16.json`: which library exports each symbol on iOS 14 and 16.
- `shaders/angle.metallib`: ANGLE's Metal shaders, compiled for iOS 14.
- `resources/WebCore` and `resources/WebKit`: the files from WebCore.framework, and two from WebKit.framework and WebKitLegacy.framework, all from iOS 17.7.

Then run:

    scripts/libraries.sh        # converts the libraries
    scripts/test-first-use.sh   # checks the switching code on this Mac
    scripts/package.sh          # builds and checks all three packages

`make` on its own compiles Tsumugi's own code without those files, but it can't make a package.

`scripts/page.sh` opens one of the pages in `tests` on a device and prints what it found.
