#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
for name in WebKit TsumugiWebKit.dylib; do
 xcrun --sdk macosx clang -Wall -Werror -fno-objc-arc -O2 -framework Foundation -dynamiclib Mock.m -o "$tmp/$name"
done
xcrun --sdk macosx clang -I../../Tweak -Wall -Werror -fobjc-arc -O2 -framework Foundation Test.m -o "$tmp/driver"
"$tmp/driver" "$tmp/WebKit" "$tmp/TsumugiWebKit.dylib"
