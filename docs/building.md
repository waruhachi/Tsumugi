# Building

You need a Mac with Xcode and its Metal toolchain, [this fork of Theos](https://github.com/waruhachi/theos), which has RootHide support and the XPC headers, and `uv`, `dpkg`, `ldid` and `xz` from Homebrew. 1.0.0 was built with Xcode 27.1. Set `THEOS` to the folder of that Theos, then run:

    scripts/apple.sh                 # downloads the parts of iOS 17.7 that Tsumugi is made from
    scripts/libraries.sh             # converts the libraries, adds the fixes and builds the JavaScript engine
    scripts/test-first-use.sh        # checks the switching code on this Mac
    scripts/test-kinds.sh            # checks which apps Tsumugi works in on this Mac
    scripts/test-rules.sh            # checks the settings and the website rules on this Mac
    scripts/test-settings-tool.sh    # checks which apps may save settings on this Mac
    scripts/test-choicy.sh           # checks when Choicy's settings keep Tsumugi off on this Mac
    scripts/test-short-functions.sh  # checks the copies of short functions on this Mac
    scripts/test-notifications.sh    # checks the translated notification messages on this Mac
    scripts/package.sh               # builds and checks all three packages

`scripts/test-first-use.sh arm64e` checks the switching code the way Safari and the page processes run it on chips since the A12. The Mac has to allow arm64e programs.

`make` on its own compiles Tsumugi's own code without the first two steps, but it can't make a package.

## Apple's files

Apple's libraries can't be shared in this repository, so `scripts/apple.sh` gets them from Apple. It downloads 2.3 GB: the shared caches from iPadOS 17.7.12 (21H472, iPad7,5) and iOS 17.7.2 (21H221, iPhone11,8), and the files that WebCore, WebKit and WebKitLegacy load. They go into `Inputs/`, take 8 GB there and are checked against the lists in `scripts/apple`.

Two more things come from iOS 14 and 16, and the repository has the few lines that are needed from them:

- `scripts/converter/exports-14.json` and `exports-16.json` say which of Apple's libraries has each symbol that Tsumugi uses. If a change makes it use another one, `scripts/libraries.sh` stops and names it. `scripts/converter/exports.py` adds it.
- `scripts/converter/class-sizes.json` has the sizes of WebKit's classes in iOS 16.3.1.

## WebKit's source

The first run of `scripts/libraries.sh` downloads the parts of WebKit's source that the fixes need and compiles them with Xcode. That needs about 5 GB of free space in `build/fixes`. [scripts/fixes](../scripts/fixes) explains how they get into Apple's libraries.

The JavaScript engine is built from the public source as well, in `build/engine`, and needs another 2 GB. [scripts/engine](../scripts/engine) has the details. To compare the two, `ENGINE=apple scripts/libraries.sh join` puts Apple's engine in. Run `scripts/libraries.sh join` afterwards, because the packages are meant to have Tsumugi's own.

One missing symbol keeps the libraries from loading at all. After a change to them, `python3 scripts/converter/imports_check.py 14 arm64 CACHE` lists what an iOS version lacks. Give it the shared cache from iOS 14.0 for set 14 and from iOS 16.0 for set 16, the oldest version each set has to run on.

For chips since the A12, the iOS 14 and 15 set also has `TsumugiCxx`, the C++ library from iOS 17.7. iOS 14 signs the function tables of C++ objects differently from iOS 15 and later, so the converted libraries crash as soon as they use an object from iOS 14's own C++ library. `scripts/converter/cxx_library.py` points them to `TsumugiCxx`.

## Releases

GitHub builds the packages of a release from this repository, in [packages.yml](../.github/workflows/packages.yml). That takes about an hour and a half. It starts with a tag that has the same name as the version in `layout/DEBIAN/control`, or with Run workflow on the repository's Actions page. The packages end up in a draft release, which is public once someone publishes it. 1.0.0 was still built on a Mac and has the same content as GitHub's build of it.

## Checking a build

`scripts/compare.py OLD.deb NEW.deb` lists what differs between two packages, for example between a release and your own build of it.

`scripts/test-app.sh Permissions` and `tests/Permissions/run.py` check on a device that a page never gets a process that may do more than its website.

`scripts/page.sh` opens one of the pages in `tests` on a device and prints what it found. After a change in `scripts/fixes`, run it with `tests/Fixes`, which uses the added functions that call back into Apple's code.
