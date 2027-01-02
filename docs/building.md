# Building

You need [this fork of Theos](https://github.com/waruhachi/theos), which has RootHide support and the XPC headers, [uv](https://docs.astral.sh/uv/) and these files in `Inputs/`. They are Apple's, so they aren't in the repository.

- `WebKit-arm64/` and `WebKit-arm64e/`: the shared caches from iPadOS 17.7.12 (21H472, iPad7,5) and iOS 17.7.2 (21H221, iPhone11,8). 17.7.2 only comes as an update file, so `ipsw ota extract --cryptex system` takes the libraries out of it.
- `20D67-arm64e/`: the shared cache from iOS 16.3.1, used to check class sizes.
- `exports14.json` and `exports16.json`: which library exports each symbol on iOS 14 and 16.
- `shaders/angle.metallib`: ANGLE's Metal shaders, compiled for iOS 14.
- `resources/WebCore` and `resources/WebKit`: the files from WebCore.framework, and two from WebKit.framework and WebKitLegacy.framework, all from iOS 17.7.

Set `THEOS` to the folder of that Theos, then run:

    scripts/libraries.sh             # converts the libraries, adds the fixes and builds the JavaScript engine
    scripts/test-first-use.sh        # checks the switching code on this Mac
    scripts/test-rules.sh            # checks the settings and the website rules on this Mac
    scripts/test-settings-tool.sh    # checks which apps may save settings on this Mac
    scripts/test-short-functions.sh  # checks the copies of short functions on this Mac
    scripts/package.sh               # builds and checks all three packages

`scripts/test-first-use.sh arm64e` checks the switching code the way Safari and the page processes run it on chips since the A12. The Mac has to allow arm64e programs.

`make` on its own compiles Tsumugi's own code without those files, but it can't make a package.

The first run downloads the parts of WebKit's source that the fixes need and compiles them with Xcode. That needs about 5 GB of free space in `build/fixes`. [scripts/fixes](../scripts/fixes) explains how they get into Apple's libraries.

The JavaScript engine is built from the public source as well, in `build/engine`, and needs another 2 GB. [scripts/engine](../scripts/engine) has the details. To compare the two, `ENGINE=apple scripts/libraries.sh join` puts Apple's engine in. Run `scripts/libraries.sh join` afterwards, because the packages are meant to have Tsumugi's own.

One missing symbol keeps the libraries from loading at all. After a change to them, `python3 scripts/converter/imports_check.py 14 arm64 CACHE` lists what an iOS version lacks. Give it the shared cache from iOS 14.0 for set 14 and from iOS 16.0 for set 16, the oldest version each set has to run on.

For chips since the A12, the iOS 14 and 15 set also has `TsumugiCxx`, the C++ library from iOS 17.7. iOS 14 signs the function tables of C++ objects differently from iOS 15 and later, so the converted libraries crash as soon as they use an object from iOS 14's own C++ library. `scripts/converter/cxx_library.py` points them to `TsumugiCxx`.

`scripts/test-app.sh Permissions` and `tests/Permissions/run.py` check on a device that a page never gets a process that may do more than its website.

`scripts/page.sh` opens one of the pages in `tests` on a device and prints what it found. After a change in `scripts/fixes`, run it with `tests/Fixes`, which uses the added functions that call back into Apple's code.
