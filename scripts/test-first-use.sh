#!/bin/bash
# usage: test-first-use.sh   checks on this Mac that nothing is loaded before a class is first used, and that everything is switched after that
set -euo pipefail
cd "$(dirname "$0")/.."
work=$(mktemp -d "$PWD/build/first-use.XXXXXX")
mkdir "$work/lib"
trap 'rm -rf "$work"' EXIT
sdk=$(xcrun -sdk macosx --show-sdk-path)
flags=(-isysroot "$sdk" -g -Wall -framework Foundation -ISources/Switch -DDEBUG=1)

xcrun clang "${flags[@]}" -fobjc-arc -dynamiclib Tests/FirstUse/Library.m -install_name "$work/lib/WebKit" -o "$work/lib/WebKit"
xcrun clang "${flags[@]}" -fobjc-arc -dynamiclib -DNEW Tests/FirstUse/Library.m -install_name @loader_path/TsumugiWebKit.dylib -o "$work/lib/TsumugiWebKit.dylib"
for name in Classes FirstUse Images Report; do
    [ $name = Report ] && arc=-fobjc-arc || arc=-fno-objc-arc
    xcrun clang -isysroot "$sdk" -g -Wall -DDEBUG=1 $arc -c Sources/Switch/Tsumugi$name.m -o "$work/$name.o"
done
xcrun clang "${flags[@]}" -fobjc-arc -dynamiclib Tests/FirstUse/App.m "$work/lib/WebKit" -o "$work/App"
xcrun clang "${flags[@]}" -fobjc-arc -dynamiclib Tests/FirstUse/Late.m "$work/lib/WebKit" -o "$work/Late"
xcrun clang "${flags[@]}" -fobjc-arc Tests/FirstUse/main.m "$work"/*.o -lsandbox -o "$work/test"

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
run pages shared
exit $status
