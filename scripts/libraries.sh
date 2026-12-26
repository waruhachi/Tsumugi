#!/bin/bash
# usage: libraries.sh [support|join]   converts iOS 17's WebKit into build/universal/14 (for iOS 14 and 15) and build/universal/16 (for iOS 16 and 17), for both chip types; "support" only rebuilds our own libraries, "join" only signs and joins
set -euo pipefail
cd "$(dirname "$0")/.."
[ "${1:-}" = join ] || scripts/support.sh

convert() {
    local system=$1 arch=$2 out=build/libraries/$1 log=build/convert-$1-$2.log
    python3 scripts/converter/build.py $arch $system > "$log" 2>&1 || { tail -20 "$log"; return 1; }
    printf 'Tsumugi%s\n' JavaScriptCore WebCore WebKit WebKitLegacy | xargs -P 2 -I{} uv run -q --no-project --with capstone python scripts/converter/thread_slots.py --write $arch $system {} >> "$log" 2>&1 || { tail -20 "$log"; return 1; }
    [ $system = 16 ] || python3 scripts/converter/islands.py $out/*.$arch.dylib >> "$log" 2>&1 || { tail -20 "$log"; return 1; }
    [ -z "$(cat $out/*.$arch.dylib.missing.txt | sort -u | grep -v '^$')" ] || { echo "$system $arch lacks:"; cat $out/*.$arch.dylib.missing.txt | sort -u; }
    echo "converted $system $arch"
}

if [ -z "${1:-}" ]; then
    python3 scripts/converter/growth.py
    export -f convert
    printf '%s\n' "16 arm64e" "16 arm64" "14 arm64" "14 arm64e" | xargs -P 2 -I{} bash -c 'convert {}'
fi

join() {
    local system=$1 name=$2 folder=build/libraries/$1
    codesign -f -s - $folder/$name.arm64.dylib $folder/$name.arm64e.dylib 2>/dev/null
    lipo -create $folder/$name.arm64.dylib $folder/$name.arm64e.dylib -output build/universal/$system/$name.dylib
}

for system in 14 16; do
    rm -rf build/universal/$system
    mkdir -p build/universal/$system
    for file in build/libraries/$system/*.arm64.dylib; do join $system "$(basename "$file" .arm64.dylib)" & done
    wait
done

for file in build/universal/*/*.dylib; do
    ! otool -l "$file" | /usr/bin/grep -q "sectname __swift5_" || { echo "$file still shows its Swift records"; exit 1; }
done
ls build/universal/*
