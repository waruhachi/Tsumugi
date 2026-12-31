# The JavaScript engine

WebKit's JavaScript engine is public except for a few small parts, so Tsumugi can build it from source. That makes it possible to add fixes that WebKit published for it later. [fixes.md](fixes.md) lists them.

The result takes the place of Apple's `TsumugiJavaScriptCore` in the packages. `ENGINE=apple scripts/libraries.sh join` puts Apple's in, to compare the two.

## Building

`scripts/libraries.sh` runs `build.sh` after the other libraries are done. You need Xcode, about 2 GB of free space for `build/engine` and the files that [Building](../../docs/building.md) names. The first run downloads the source.

| Step | What it does |
| --- | --- |
| `build.sh source` | Downloads `WebKit-7618.3.11.13.3` and applies the patches |
| `build.sh compile` | Lets WebKit's own Xcode projects compile it for both chip types |
| `build.sh link` | Makes one library for iOS 14 and 15 and one for iOS 16 and 17, for each chip type |
| `build.sh check` | Compares the result with Apple's engine, the other libraries and what each iOS has |

On its own, `build.sh` does all four. A change in a patch, a header, a compiler option or Xcode's version makes it compile everything again, because Xcode doesn't notice all of these. `link` stops if the compiled files don't match the patches any more. `WEBKIT_SOURCE` can name a checkout you already have, and `CORES` sets how many files are compiled at the same time.

## What is changed

| Patch | What it holds |
| --- | --- |
| `patches/build.patch` | What the public Xcode needs to build this version, and what iOS 14 and 15 need to run it |
| `patches/fixes.patch` | The changes in [fixes.md](fixes.md) |
| `patches/cage.patch` | The JIT cage of the A15 and newer, which the public source only has in parts |

Six settings differ from what this version's projects or the newest SDK would do. Without them the engine builds, but it gives wrong results, crashes or is slow.

- The address limit is the one of iOS 14 to 17. `scripts/fixes/headers/system` has it, and a check in `build.patch` stops the build if a newer SDK's is used.
- ThinLTO is on, as in Apple's builds.
- `LowLevelInterpreter.cpp` is left out of ThinLTO, or the linker reorders the parts of the WebAssembly interpreter.
- On newer chips clang may not move repeated code into functions of its own. The check of return addresses fails if it does.
- Signed overflow, endless loops and numbers that are too large for an integer are defined, as in today's WebKit. This source relies on what older compilers did with them. With ThinLTO, copying `Infinity` from a `Float64Array` into an `Int32Array` once gave -1.
- The checks of the C++ library are on. Apple's engine has them too, but WebKit's projects turn them on only for iOS 17 and later.

The public source also turns off a few things that Apple's own build has. `build.patch` turns them back on, so the engine behaves like Apple's:

- Five behaviours stay off in apps built with an SDK older than 17.4 or 18. Apple's list of them is private, so this one follows what the compiled engine does.
- The memory for object layouts is reserved in one step instead of twice the size.
- Cached files can be marked as purgeable, locale names are cleaned up with Apple's version of ICU, and bytecode caches have to be in a protected folder.

Calls such as `dlopen` go to `TsumugiSupport`, as they do in Apple's converted libraries. `headers/TsumugiNames.h` renames them, and `check` stops if one is missed.

## The JIT cage

The A15 and newer can limit what JIT code may call. WebKit's source has the places where this is used, but Apple keeps the file with the details private. `headers/cage/WebKitAdditions/JITCageAdditions.h` was written for Tsumugi from what Apple's compiled engine in iOS 17.7 does. It holds none of Apple's source.

## Adding a fix

1. Run `build.sh source` and change the files in `build/engine/source`.
2. Add the change to `patches/fixes.patch` and list it in `fixes.md`.
3. Check that the bug exists in this source. Some fixes repair mistakes that came later, and those can break this version.
4. Look for later corrections of the same change. Some fixes had mistakes that WebKit repaired weeks or months afterwards.
5. Look for parts of the change in WebCore, also in the changes it builds on. Apple's WebCore stays as it is, so the engine has to do those parts itself. `constructFunctionSkippingEvalEnabledCheck` does that for event handler attributes.
6. Don't change `OptionsList.h` or the layout of a class that WebCore uses. Apple's WebCore was compiled against the old one.
7. Run `build.sh`, then `scripts/libraries.sh join`, which also links and checks the engine again.

## Licenses

The patches have the license of the file they change: LGPL 2.1 or BSD. `headers`, `sources` and `tools` were written for Tsumugi. The one file that comes from Apple's SDK, `mach_exc.defs`, is read from your Xcode and isn't in the repository.
