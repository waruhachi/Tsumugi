#!/bin/bash
# usage: [VARIANT=debug] package.sh [rootful|rootless|roothide]...   builds packages into packages/, all three unless named, and checks each one. Needs build/universal from libraries.sh.
# Theos keeps every scheme's objects in one folder, so each is built in a copy of its own.
set -uo pipefail
cd "$(dirname "$0")/.."
export THEOS=${THEOS:?set THEOS to the Theos folder}
root=$PWD variant=${VARIANT:-release}
work=$(mktemp -d "$root/build/package.XXXXXX")
trap 'rm -rf "$work"' EXIT
mkdir -p packages

build() {
    local scheme=$1 copy=$work/$1 log=build/package-$1-$variant.log final= deb files own name
    [ $variant = release ] && final=FINALPACKAGE=1
    mkdir -p "$copy/build"
    cp -Rc Makefile Tweak Helper Shared Support SettingsTool CheckTool Preferences layout "$copy/"
    ln -s "$root/Inputs" "$copy/Inputs"
    ln -s "$root/build/universal" "$copy/build/universal"
    ln -s "$root/build/support" "$copy/build/support"

    make -C "$copy" package $final THEOS_PACKAGE_SCHEME=${scheme#rootful} _THEOS_PLATFORM_DPKG_DEB_COMPRESSION=xz > "$log" 2>&1 || { echo "$scheme: failed"; tail -20 "$log"; return 1; }
    ! /usr/bin/grep -i "warning" "$log" || { echo "$scheme: has warnings"; return 1; }

    deb=$(ls "$copy"/packages/*.deb)
    files=$work/$scheme-files
    dpkg-deb -x "$deb" "$files"
    [ $scheme = roothide ] || ! /usr/bin/grep -rla libroothide "$files" || { echo "$scheme: links libroothide"; return 1; }

    own=$(find "$files" -name 'Tsumugi.dylib' -o -name 'TsumugiHelper.dylib' -o -name 'TsumugiSupport.dylib' -o -name TsumugiPreferences -type f -o -name tsumugi-settings -o -name tsumugi-check)
    [ "$(echo "$own" | wc -l)" -eq 7 ] || { echo "$scheme: parts missing"; return 1; }
    [ $variant != release ] || ! /usr/bin/grep -laE "TsumugiReport|TSUMUGI_REPORT|NSLog" $own || { echo "$scheme: has debug strings"; return 1; }
    [ "$(find "$files" -path '*lib/tsumugi/14/*.dylib' | wc -l)" -eq 11 ] && [ "$(find "$files" -path '*lib/tsumugi/16/*.dylib' | wc -l)" -eq 10 ] || { echo "$scheme: libraries missing"; return 1; }
    dpkg-deb -c "$deb" | /usr/bin/grep -qE '^-rwsr-xr-x root/(wheel|root) .*tsumugi-settings$' || { echo "$scheme: tsumugi-settings can't save"; return 1; }

    # dpkg sorts 1.0.0~rc.1 before 1.0.0, but GitHub changes a ~ in the name of an uploaded file.
    name=$(basename "$deb" | tr '~' -)
    mv "$deb" "packages/$name"
    echo "$scheme: packages/$name $(du -h "packages/$name" | cut -f1)"
}

status=0
jobs=()
for scheme in "${@:-rootful}" $([ $# = 0 ] && echo rootless roothide); do build "$scheme" & jobs+=($!); done
for job in "${jobs[@]}"; do wait "$job" || status=1; done
exit $status
