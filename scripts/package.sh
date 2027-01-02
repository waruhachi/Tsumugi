#!/bin/bash
# usage: [VARIANT=debug] [ONE_BY_ONE=1] [COMPRESSION=gzip THEOS_PLATFORM_DEB_COMPRESSION_LEVEL=1] package.sh [rootful|rootless|roothide]...   builds packages into packages/, all three unless named, and checks each one. A release runs the tests that need no device first. Needs build/universal from libraries.sh.
# Theos keeps every scheme's objects in one folder, so each is built in a copy of its own.
set -uo pipefail
cd "$(dirname "$0")/.."
export THEOS=${THEOS:?set THEOS to the Theos folder}
root=$PWD variant=${VARIANT:-release}
sdk=$THEOS/sdks/iPhoneOS$(sed -n 's/.*TARGET = iphone:clang:\([^:]*\):.*/\1/p' Makefile).sdk
work=$(mktemp -d "$root/build/package.XXXXXX")
trap 'rm -rf "$work"' EXIT
mkdir -p packages

if [ $variant = release ]; then
    for test in kinds rules settings-tool choicy short-functions notifications first-use piped-errors; do
        scripts/test-$test.sh > "build/test-$test.log" 2>&1 || { echo "test-$test.sh failed"; tail -20 "build/test-$test.log"; exit 1; }
    done
fi

build() {
    local scheme=$1 copy=$work/$1 log=build/package-$1-$variant.log final= deb blocks files binaries own link name engine
    [ $variant = release ] && final=FINALPACKAGE=1
    mkdir -p "$copy/build"
    cp -Rc Makefile Tweak Helper Shared Support SettingsTool CheckTool Preferences ControlCenter layout "$copy/"
    ln -s "$root/Inputs" "$copy/Inputs"
    ln -s "$root/build/universal" "$copy/build/universal"
    ln -s "$root/build/support" "$copy/build/support"

    make -C "$copy" package $final THEOS_PACKAGE_SCHEME=${scheme#rootful} _THEOS_PLATFORM_DPKG_DEB_COMPRESSION=${COMPRESSION:-xz} > "$log" 2>&1 || { echo "$scheme: failed"; tail -20 "$log"; return 1; }
    ! /usr/bin/grep -i "warning" "$log" || { echo "$scheme: has warnings"; return 1; }

    deb=$(ls "$copy"/packages/*.deb)
    if [ "${COMPRESSION:-xz}" = xz ]; then
        ar p "$deb" data.tar.xz > "$copy/data.tar.xz"
        blocks=$(xz --robot --list "$copy/data.tar.xz" | awk '$1 == "file" { print $3 }')
        [ "$blocks" = 1 ] || { echo "$scheme: packed in ${blocks:-0} blocks, so installing it takes too much memory"; return 1; }
    fi

    files=$work/$scheme-files
    dpkg-deb -x "$deb" "$files" || { echo "$scheme: can't be unpacked"; return 1; }
    [ $scheme = roothide ] || ! /usr/bin/grep -rla libroothide "$files" || { echo "$scheme: links libroothide"; return 1; }

    # Every library and program, not only WebKit's: a second segment with code crashes chips since the A12, and so do signed classes before iOS 15.4 and iOS 14's own C++ library.
    binaries=$work/$scheme-binaries
    find "$files" -type f -exec sh -c 'file -b "$1" | grep -q Mach-O' _ {} \; -print0 > "$binaries"
    xargs -0 python3 scripts/converter/code_segment_check.py < "$binaries" || { echo "$scheme: has code that can't run"; return 1; }
    xargs -0 python3 scripts/converter/class_data.py --check < "$binaries" || { echo "$scheme: has classes that older iOS can't read"; return 1; }
    xargs -0 python3 scripts/converter/cxx_library.py --check < "$binaries" || { echo "$scheme: uses iOS 14's C++ library"; return 1; }

    own=$(find "$files" -name 'Tsumugi.dylib' -o -name 'TsumugiHelper.dylib' -o -name 'TsumugiSupport.dylib' -o -name TsumugiPreferences -type f -o -name TsumugiControlCenter -type f -o -name tsumugi-settings -o -path '*/usr/libexec/tsumugi/com.apple.WebKit.GPU' -o -name tsumugi-check-start)
    [ "$(echo "$own" | wc -l)" -eq 9 ] || { echo "$scheme: parts missing"; return 1; }
    [ $variant != release ] || ! /usr/bin/grep -laE "TsumugiReport|TSUMUGI_REPORT|NSLog" $own || { echo "$scheme: has debug strings"; return 1; }
    [ "$(find "$files" -path '*lib/tsumugi/14/*.dylib' | wc -l)" -eq 12 ] && [ "$(find "$files" -path '*lib/tsumugi/16/*.dylib' | wc -l)" -eq 10 ] || { echo "$scheme: libraries missing"; return 1; }

    # The check runs in a sandbox that keeps it from loading the jailbreak's libraries, so with one of them it can't even start.
    for link in $(echo "$own" | /usr/bin/grep -E 'com.apple.WebKit.GPU$|tsumugi-check-start$' | xargs otool -L | awk '/^\t/ { print $1 }' | sort -u); do
        [ -e "$sdk${link%.dylib}.tbd" ] || { echo "$scheme: the check links $link, which iOS doesn't have"; return 1; }
    done

    # Not grep -q, which stops reading at the first match and makes dpkg-deb fail.
    dpkg-deb -c "$deb" | /usr/bin/grep -E '^-rwsr-xr-x root/(wheel|root) .*tsumugi-settings$' > /dev/null || { echo "$scheme: tsumugi-settings can't save"; return 1; }

    # Apple's libraries lose this entry when they are taken out of the shared cache.
    engine="Apple's JavaScript engine"
    ! otool -l "$(find "$files" -path '*lib/tsumugi/16/TsumugiJavaScriptCore.dylib')" | /usr/bin/grep SOURCE_VERSION > /dev/null || engine="own JavaScript engine"

    # dpkg sorts 1.0.0~rc.1 before 1.0.0, but GitHub changes a ~ in the name of an uploaded file.
    name=$(basename "$deb" | tr '~' -)
    mv "$deb" "packages/$name"
    rm -rf "$copy" "$files"
    echo "$scheme: packages/$name $(du -h "packages/$name" | cut -f1), $engine"
}

status=0
jobs=()
for scheme in "${@:-rootful}" $([ $# = 0 ] && echo rootless roothide); do
    if [ -n "${ONE_BY_ONE:-}" ]; then
        build "$scheme" || status=1
    else
        build "$scheme" & jobs+=($!)
    fi
done
for job in ${jobs[@]+"${jobs[@]}"}; do wait "$job" || status=1; done
exit $status
