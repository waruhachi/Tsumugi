# Building

You need a Mac with Xcode and its Metal toolchain, [this fork of Theos](https://github.com/waruhachi/theos), which has RootHide support and the XPC headers, and `uv`, `dpkg`, `ldid` and `xz` from Homebrew. 1.0.0 was built with Xcode 27.1. Set `THEOS` to the folder of that Theos, then run:

    scripts/apple.sh            # downloads the parts of iOS 17.7 that Tsumugi is made from
    scripts/libraries.sh        # converts the libraries, adds the fixes and builds the JavaScript engine
    scripts/test-first-use.sh   # checks the switching code on this Mac
    scripts/test-rules.sh       # checks the settings and the website rules on this Mac
    scripts/package.sh          # builds and checks all three packages

`make` on its own compiles Tsumugi's own code without the first two steps, but it can't make a package.

## Apple's files

Apple's libraries can't be shared in this repository, so `scripts/apple.sh` gets them from Apple. It downloads 2.3 GB: the shared caches from iPadOS 17.7.12 (21H472, iPad7,5) and iOS 17.7.2 (21H221, iPhone11,8), and the files that WebCore, WebKit and WebKitLegacy load. They go into `Inputs/`, take 8 GB there and are checked against the lists in `scripts/apple`.

Two more things come from iOS 14 and 16, and the repository has the few lines that are needed from them:

- `scripts/converter/exports-14.json` and `exports-16.json` say which of Apple's libraries has each symbol that Tsumugi uses. If a change makes it use another one, `scripts/libraries.sh` stops and names it. `scripts/converter/exports.py` adds it.
- `scripts/converter/class-sizes.json` has the sizes of WebKit's classes in iOS 16.3.1.

## WebKit's source

The first run of `scripts/libraries.sh` downloads the parts of WebKit's source that the fixes need and compiles them with Xcode. That needs about 5 GB of free space in `build/fixes`. [scripts/fixes](../scripts/fixes) explains how they get into Apple's libraries.

The JavaScript engine is built from the public source as well, in `build/engine`, and needs another 2 GB. [scripts/engine](../scripts/engine) has the details. To compare the two, `ENGINE=apple scripts/libraries.sh join` puts Apple's engine in. Run `scripts/libraries.sh join` afterwards, because the packages are meant to have Tsumugi's own.

## Checking a build

`scripts/compare.py OLD.deb NEW.deb` lists what differs between two packages, for example between a release and your own build of it.

`scripts/test-app.sh Permissions` and `tests/Permissions/run.py` check on a device that a page never gets a process that may do more than its website.

`scripts/page.sh` opens one of the pages in `tests` on a device and prints what it found. After a change in `scripts/fixes`, run it with `tests/Fixes`, which uses the added functions that call back into Apple's code.
