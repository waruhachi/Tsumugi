#!/bin/bash
# usage: test-first-use.sh [arm64e]   checks on this Mac that nothing is loaded before a class is first used, and that everything is switched after that
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build
work=$(mktemp -d "$PWD/build/first-use.XXXXXX")
mkdir "$work/lib"
trap 'rm -rf "$work"' EXIT
sdk=$(xcrun -sdk macosx --show-sdk-path)
arch=(-arch "${1:-$(uname -m)}")
flags=("${arch[@]}" -isysroot "$sdk" -g -Wall -framework Foundation -IShared/TsumugiSwitch -DDEBUG=1)

xcrun clang "${flags[@]}" -fobjc-arc -dynamiclib tests/FirstUse/TsumugiTestLibrary.m -install_name "$work/lib/WebKit" -o "$work/lib/WebKit"
xcrun clang "${flags[@]}" -fobjc-arc -dynamiclib -DNEW tests/FirstUse/TsumugiTestLibrary.m -install_name @loader_path/TsumugiWebKit.dylib -o "$work/lib/TsumugiWebKit.dylib"
for name in Classes FirstUse Hooks Images Report; do
    [ $name = Report ] && arc=-fobjc-arc || arc=-fno-objc-arc
    xcrun clang "${arch[@]}" -isysroot "$sdk" -g -Wall -DDEBUG=1 $arc -c Shared/TsumugiSwitch/Tsumugi$name.m -o "$work/$name.o"
done
xcrun clang "${flags[@]}" -fobjc-arc -dynamiclib tests/FirstUse/TsumugiTestApp.m "$work/lib/WebKit" -o "$work/App"
xcrun clang "${flags[@]}" -fobjc-arc -dynamiclib tests/FirstUse/TsumugiTestLate.m "$work/lib/WebKit" -o "$work/Late"
xcrun clang "${flags[@]}" -fobjc-arc -dynamiclib tests/FirstUse/TsumugiTestEarly.m "$work/lib/WebKit" -o "$work/Early"
xcrun clang "${flags[@]}" -fobjc-arc -dynamiclib tests/FirstUse/TsumugiTestLoads.m "$work/Early" "$work/lib/WebKit" -o "$work/Loads"
xcrun clang "${flags[@]}" -fobjc-arc -dynamiclib tests/FirstUse/TsumugiTestHooks.m "$work/lib/WebKit" -o "$work/Hooks"
xcrun clang "${flags[@]}" -fobjc-arc -dynamiclib -DSECOND tests/FirstUse/TsumugiTestHooks.m "$work/lib/WebKit" -o "$work/Hooks2"
for index in {0..7}; do xcrun clang "${flags[@]}" -fobjc-arc -dynamiclib -DRACED=WKRaced$index -DRACER=TsumugiTestRacer$index tests/FirstUse/TsumugiTestRacer.m "$work/lib/WebKit" -o "$work/Racer$index" & done
wait
xcrun clang "${flags[@]}" -fobjc-arc tests/FirstUse/main.m "$work"/*.o -lsandbox -o "$work/test"

status=0
run() {
    "$work/test" "$work/lib" "$1" "$2" > "$work/out" 2> "$work/log" && { echo "ok   $1, $2: $(grep -c '^ok' "$work/out") checks"; return; }
    status=1
    echo "FAIL $1, $2"
    grep -v '^ok' "$work/out"
    tail -40 "$work/log"
}

for order in linked after late; do
    for mode in subclass plain shared cached "laid out" runtime thread missing; do run "$order" "$mode"; done
done
run "at once" subclass
run loading category
run pages shared
run hooked tweaks
for round in {1..10}; do run racing 8; done
exit $status
