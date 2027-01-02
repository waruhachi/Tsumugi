#!/bin/bash
# usage: test-piped-errors.sh [arm64e]   checks on this Mac that an app which reads its own standard error through a pipe doesn't hang when the new framework loads
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build
work=$(mktemp -d "$PWD/build/piped-errors.XXXXXX")
mkdir "$work/lib"
trap 'rm -rf "$work"' EXIT
sdk=$(xcrun -sdk macosx --show-sdk-path)
arch=(-arch "${1:-$(uname -m)}")
flags=("${arch[@]}" -isysroot "$sdk" -g -Wall -framework Foundation -IShared/TsumugiSwitch -DDEBUG=1)

# WebKit and WebCore have 622 classes between them. The runtime's lines about this many don't fit in a pipe either.
{
    echo '#import <Foundation/Foundation.h>'
    for index in $(seq 600); do echo "@interface WKPiped$index : NSObject @end @implementation WKPiped$index @end"; done
} > "$work/classes.m"

xcrun clang "${flags[@]}" -fobjc-arc -dynamiclib "$work/classes.m" -install_name "$work/lib/WebKit" -o "$work/lib/WebKit"
xcrun clang "${flags[@]}" -fobjc-arc -dynamiclib "$work/classes.m" -install_name @loader_path/TsumugiWebKit.dylib -o "$work/lib/TsumugiWebKit.dylib"
for name in Classes Hooks Images Report; do
    [ $name = Report ] && arc=-fobjc-arc || arc=-fno-objc-arc
    xcrun clang "${arch[@]}" -isysroot "$sdk" -g -Wall -DDEBUG=1 $arc -c Shared/TsumugiSwitch/Tsumugi$name.m -o "$work/$name.o"
done
xcrun clang "${flags[@]}" -fobjc-arc tests/PipedErrors/main.m "$work"/*.o -lsandbox -o "$work/test"

status=0
code=0
"$work/test" "$work/lib" plain > "$work/out" 2>&1 || code=$?
if [ $code = 3 ]; then echo "ok   plain: hangs, as it does in the app"; else status=1; echo "FAIL plain: ended with $code instead of hanging, so this test can't tell"; fi

code=0
"$work/test" "$work/lib" switch > "$work/out" 2>&1 || code=$?
if [ $code = 0 ]; then echo "ok   switch: $(grep -c '^ok' "$work/out") checks"; else status=1; echo "FAIL switch: ended with $code"; cat "$work/out"; fi
exit $status
