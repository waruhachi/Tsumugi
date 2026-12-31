# Fixes for WebCore, WebKit and ANGLE

Apple kept fixing WebKit after the last iOS 17, and it publishes the changes. This folder adds them to the libraries that `scripts/converter` makes from iOS 17.7. [bugs.md](bugs.md) lists what is fixed and what is still open.

Only the [JavaScript engine](../engine) can be built as a whole. Apple's build of the rest has parts that aren't public, so only the functions that a fix changes are compiled, from the public source `WebKit-7618.3.11.10.5`, and put into Apple's file.

## Building

`scripts/libraries.sh` runs `build.sh` after it has converted the libraries. You need Xcode and about 5 GB of free space for `build/fixes`. The first run downloads the source.

| Step | What it does |
| --- | --- |
| `build.sh source` | Downloads the source and applies the patches to a second copy of it |
| `build.sh headers` | Lets WebKit's own projects and scripts write the headers they generate |
| `build.sh compile` | Compiles every file that has a function on a list, for both chip types |
| `build.sh add` | Puts the functions into the files in `build/libraries` |

On its own, `build.sh` does all four and skips what hasn't changed. `WEBKIT_SOURCE` can name a checkout you already have.

## How a function gets into Apple's file

The converter leaves an empty section at the end of the library's code (`code_room` in `scripts/converter/libraries.json`). `tools/add_functions.py` copies our function there, along with anything it calls that Apple's file has no copy of. The first instruction of Apple's function then becomes a jump to ours. All functions are found by name, never by address.

Three fixes don't need new code. `tools/stream_scripts.py` changes scripts that WebCore holds as text. `tools/audio_buffer.py` and `tools/occlusion_query.py` remove branches that skip a check or a clean-up.

## Adding a fix

1. Add the change to `patches/WebCore.patch`, `patches/WebKit.patch` or `patches/ANGLE.patch`. New files go into `sources`.
2. Run `scripts/libraries.sh` once if `build/fixes/converted` doesn't exist yet.
3. Run `build.sh lists WebCore`, or the name of the library you changed. This needs [uv](https://docs.astral.sh/uv/). The first time it compiles the whole library.
4. Read `build/fixes/reports`. It shows how Apple's version of each replaced function differs from the public source. A big difference can mean that Apple changed the function too, and that change would be lost.
5. Run `build.sh compile add`.

`build.sh lists` finds the functions that changed and every caller that has one of them built in. Then it compares how Apple's functions and ours take their arguments. Apple's build can turn a reference into a value or drop an argument, and a call into such a function would crash or read the wrong thing. If our code calls one, the library gets our own copy of it, marked `own` in the list. The step stops when Apple's code still calls a replaced function that differs, or when pointers are signed differently on newer chips. Such a fix stays out unless the difference can be explained. A change in a header isn't followed. Look up the other files that use it and name them in `functions/exceptions.txt` with `uses`. Some of WebKit's files need Apple's private headers and don't compile here. `build.sh lists` counts them and names the log.

The lists fit Xcode 27.1. Another version can build other functions into their callers, so run `build.sh lists` after an update.

## What was decided by hand

These files in `functions` hold what the scripts can't work out.

| File | What it holds |
| --- | --- |
| `exceptions.txt` | Fixes that Apple's file for one chip already has, files that use an edited header, new functions under Apple's names, and functions that also call Apple's version |
| `moved-arguments.txt` | Functions whose arguments Apple's build moved to other registers |
| `checked-arguments.txt`, `checked-pointers.txt` | Differences that were read and are fine |
| `new-data.txt`, `new-imports.txt` | Data and imports that Apple's file doesn't have yet |
| `extra-headers.txt` | Headers that a file gets from its neighbors when WebKit builds several files as one |

Touch events, the private parts of `Document` and a few system headers aren't public. The files in `headers` stand in for them so that the source compiles. Sizes and values in there were read from Apple's files. Code that needs the missing parts isn't used.

## Licenses

The patches change WebKit and ANGLE, so they have the license of the file they change: LGPL 2.1 or BSD. [Third-party software](../../docs/third-party.md) has the details. The files in `sources`, `headers` and `tools` were written for Tsumugi.
