#!/bin/bash
# usage: libraries.sh [support|join]   converts iOS 17's WebKit into build/universal/14 (for iOS 14 and 15) and build/universal/16 (for iOS 16 and 17), for both chip types, adds the later fixes and builds the JavaScript engine; "support" only rebuilds our own libraries, "join" only links the engine again, signs and joins
# ENGINE=apple takes Apple's JavaScript engine instead. To change between the two, "join" is enough.
set -euo pipefail
cd "$(dirname "$0")/.."
engine=${ENGINE:-own}
[ "$engine" = own ] || [ "$engine" = apple ] || { echo "ENGINE is own or apple"; exit 2; }
[ "${1:-}" = join ] || scripts/support.sh

convert() {
    local system=$1 arch=$2 out=build/libraries/$1 log=build/convert-$1-$2.log
    python3 scripts/converter/build.py $arch $system > "$log" 2>&1 || { tail -20 "$log"; return 1; }
    [ "$system $arch" != "14 arm64e" ] || python3 scripts/converter/build.py $arch $system scripts/converter/cxx.json >> "$log" 2>&1 || { tail -20 "$log"; return 1; }
    printf 'Tsumugi%s\n' JavaScriptCore WebCore WebKit WebKitLegacy | xargs -P 2 -I{} uv run -q --no-project --with capstone==5.0.9 python scripts/converter/thread_slots.py --write $arch $system {} >> "$log" 2>&1 || { tail -20 "$log"; return 1; }
    [ $system = 16 ] || python3 scripts/converter/islands.py $out/*.$arch.dylib >> "$log" 2>&1 || { tail -20 "$log"; return 1; }
    [ -z "$(cat $out/*.$arch.dylib.missing.txt | sort -u | grep -v '^$')" ] || { echo "$system $arch lacks:"; cat $out/*.$arch.dylib.missing.txt | sort -u; }
    echo "converted $system $arch"
}

if [ -z "${1:-}" ]; then
    python3 scripts/converter/growth.py
    export -f convert
    printf '%s\n' "16 arm64e" "16 arm64" "14 arm64" "14 arm64e" | xargs -P 2 -I{} bash -c 'convert {}'
    scripts/fixes/build.sh
fi

steps=()
[ -z "${1:-}" ] || steps=(link check)
[ "$engine" = apple ] || scripts/engine/build.sh ${steps[@]+"${steps[@]}"}

join() {
    local system=$1 name=$2 folder=build/libraries/$1 signed
    [ "$name-$engine" != TsumugiJavaScriptCore-own ] || folder=build/engine/libraries/$system
    signed=$(mktemp -d)

    # TsumugiCxx only exists for arm64e, so it has just one file here.
    cp $folder/$name.arm64*.dylib "$signed"
    python3 scripts/converter/class_data.py "$signed"/*
    python3 scripts/converter/cxx_library.py "$signed"/*
    python3 scripts/converter/build_id.py "$signed"/*
    codesign -f -s - "$signed"/* 2>/dev/null
    lipo -create "$signed"/* -output build/universal/$system/$name.dylib
    rm -rf "$signed"
}

for system in 14 16; do
    rm -rf build/universal/$system
    mkdir -p build/universal/$system
    for file in build/libraries/$system/*.arm64e.dylib; do join $system "$(basename "$file" .arm64e.dylib)" & done
    wait
done

python3 scripts/converter/code_segment_check.py build/universal/*/*.dylib
python3 scripts/converter/class_data.py --check build/universal/*/*.dylib
python3 scripts/converter/cxx_library.py --check build/universal/*/*.dylib
for file in build/universal/*/*.dylib; do
    ! otool -l "$file" | /usr/bin/grep "sectname __swift5_" > /dev/null || { echo "$file still shows its Swift records"; exit 1; }
done
ls build/universal/*
echo "JavaScript engine: $engine"
