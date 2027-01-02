#!/bin/bash
# usage: build.sh [source|compile|link|check]...   builds WebKit's JavaScript engine with later fixes from the public source, into build/engine/libraries; without a word it does all four steps, and it skips what is done already
# WEBKIT_SOURCE is a checkout of the tag to use instead of a download. ENGINE_FOLDER and LIBRARIES_FOLDER replace build/engine and build/libraries. CORES is how many files to compile at the same time.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
project=$(cd "$here/../.." && pwd)

tag=WebKit-7618.3.11.13.3
version=618.3.11.13.3
work=${ENGINE_FOLDER:-$project/build/engine}
converted=${LIBRARIES_FOLDER:-$project/build/libraries}
cores=${CORES:-$(($(sysctl -n hw.ncpu) * 3 / 4))}
needed=(Configurations Tools/ccache WebKitLibraries Source/bmalloc Source/WTF Source/JavaScriptCore)
export PYTHONDONTWRITEBYTECODE=1
mkdir -p "$work/logs"

common=(-ffile-prefix-map="$work/=" -Wno-missing-template-arg-list-after-template-kw -Wno-error)

# Newer compilers use what C++ leaves undefined, and this source has such places. With the first three, WebKit defines them today. The last turns on the checks of the C++ library, as in Apple's engine.
common+=(-fwrapv -fno-finite-loops -fno-strict-float-cast-overflow -D_LIBCPP_HARDENING_MODE=_LIBCPP_HARDENING_MODE_EXTENSIVE)
headers=(-isystem "$here/headers" -isystem "$project/scripts/fixes/headers/system" -isystem "$work/exceptions")

# Clang can move repeated code into functions of its own. In the engine for newer chips that broke how return addresses are signed.
newer=(-mno-outline -isystem "$here/headers/cage")

fingerprint() {
    find "$@" -type f -exec shasum -a 256 {} + | sort | shasum -a 256 | cut -d ' ' -f 1
}

is_done() {
    [ -e "$work/$1.done" ] && [ "$(cat "$work/$1.done")" = "$2" ]
}

logged() {
    local result log=$work/logs/$1.log
    shift

    # Bash only stops at a mistake inside a function when nothing checks the function's result.
    set +e
    (set -e; "$@") > "$log" 2>&1
    result=$?
    set -e

    if [ $result != 0 ]; then
        grep -E 'error:|Error ' "$log" | sort -u | head -5 || true
        echo "the whole log is in $log"
        exit 1
    fi
}

download() {
    local checkout=$work/checkout
    [ ! -e "$work/download.done" ] || return 0

    rm -rf "$checkout"
    git clone --quiet --depth 1 --filter=blob:none --no-checkout --branch $tag https://github.com/WebKit/WebKit.git "$checkout"
    git -C "$checkout" sparse-checkout set --no-cone "${needed[@]/%//}"
    git -C "$checkout" checkout --quiet
    echo $tag > "$work/download.done"
}

source_state() {
    echo "$tag $(fingerprint "$here/patches")"
}

make_source() {
    local state checkout=${WEBKIT_SOURCE:-$work/checkout} folder name
    state=$(source_state)

    if ! is_done source "$state"; then
        [ -n "${WEBKIT_SOURCE:-}" ] || download
        rm -rf "$work/source"
        for folder in "${needed[@]}"; do
            mkdir -p "$work/source/$(dirname "$folder")"
            cp -Rc "$checkout/$folder" "$work/source/$folder"
        done

        for name in build fixes cage; do
            patch --quiet -p1 -d "$work/source" < "$here/patches/$name.patch"
        done
        echo "$state" > "$work/source.done"
    fi

    echo "source is ready"
}

# WebKit catches crashes in JIT code with a server that Apple's mig tool writes. Only the SDK for the Mac has the file it is made from, and WebKit leaves the server out if it doesn't find that file.
write_exceptions() {
    local chip definitions=$1

    rm -rf "$work/exceptions"
    mkdir -p "$work/exceptions/mach"
    cd "$work/exceptions"
    cp "$definitions" mach/mach_exc.defs
    xcrun -sdk macosx mig -user /dev/null -header /dev/null -server MachExceptionsServer.c -sheader MachExceptionsServer.h "$definitions"

    for chip in arm64 arm64e; do
        xcrun -sdk iphoneos clang -target $chip-apple-ios14.0 -O2 -c MachExceptionsServer.c -o MachExceptionsServer.$chip.o
    done
}

make_exceptions() {
    local definitions state
    definitions=$(xcrun -sdk macosx --show-sdk-path)/usr/include/mach/mach_exc.defs
    state="$(fingerprint "$definitions") $(declare -f write_exceptions | shasum | cut -d ' ' -f 1)"
    ! is_done exceptions "$state" || return 0

    logged exceptions write_exceptions "$definitions"
    echo "$state" > "$work/exceptions.done"
}

xcode() {
    local name=$1 chip=$2 target=() names=
    shift 2

    # Clang only uses a precompiled header that comes first, so JavaScriptCore's own one includes the names.
    if [ "$name" = JavaScriptCore ]; then
        target=(-target JavaScriptCore)
    else
        names="-include $here/headers/TsumugiNames.h"
    fi

    # Xcode's own library isn't used, so it may leave Tsumugi's names open. link makes the ones for the packages from the same objects.
    cd "$work/source/Source/$name"
    nice -n 15 xcodebuild -project "$name.xcodeproj" ${target[@]+"${target[@]}"} -jobs "$cores" -configuration Release -sdk iphoneos \
        -disableAutomaticPackageResolution ARCHS="$chip" ONLY_ACTIVE_ARCH=NO IPHONEOS_DEPLOYMENT_TARGET=16.0 SYMROOT="$work/$chip" OBJROOT="$work/$chip" \
        WK_LTO_MODE=thin SUPPORTS_TEXT_BASED_API=NO LD_SHARED_CACHE_ELIGIBLE=NO CODE_SIGNING_ALLOWED=NO COMPILER_INDEX_STORE_ENABLE=NO GCC_TREAT_WARNINGS_AS_ERRORS=NO DEBUG_INFORMATION_FORMAT= GCC_GENERATE_DEBUGGING_SYMBOLS=NO \
        OTHER_LDFLAGS="\$(inherited) -Wl,-undefined,dynamic_lookup $work/exceptions/MachExceptionsServer.$chip.o" WARNING_CFLAGS="\$(inherited) $names $*"
}

choose_flags() {
    flags=("${common[@]}" "${headers[@]}")
    [ "$1" = arm64 ] || flags+=("${newer[@]}")
}

# Xcode doesn't notice a change in the headers or flags, so everything is compiled again after one.
compiled_state() {
    local flags
    choose_flags "$1"
    echo "$(cat "$work/source.done") $(fingerprint "$here/headers" "$project/scripts/fixes/headers/system") $(cat "$work/exceptions.done") $(declare -f xcode | shasum | cut -d ' ' -f 1) ${flags[*]} $(xcodebuild -version | tr '\n' ' ')"
}

compile() {
    local chip name state flags
    make_exceptions

    for chip in arm64 arm64e; do
        choose_flags $chip
        state=$(compiled_state $chip)
        ! is_done $chip "$state" || continue

        rm -rf "${work:?}/$chip"
        for name in bmalloc WTF JavaScriptCore; do
            logged "$chip-$name" xcode $name $chip "${flags[@]}"
        done
        echo "$state" > "$work/$chip.done"
    done

    echo "compiled"
}

link_library() {
    local system=$1 chip=$2 products=$work/$chip/Release-iphoneos file=$work/libraries/$1/TsumugiJavaScriptCore.$chip.dylib own
    own=("$converted/$system/TsumugiSupport.$chip.dylib" "$converted/$system/TsumugiBrowserEngineCore.$chip.dylib")
    if [ "$system" = 14 ]; then
        # The linker prefers the system's C++ streams over TsumugiOld's, but iOS 14 doesn't have them. So they go into the engine itself.
        own=("$converted/14/TsumugiOld.$chip.dylib" "${own[@]}" -std=c++20 -D_LIBCPP_DISABLE_AVAILABILITY "$project/Support/TsumugiStandIns/TsumugiStreams.cpp" -Wl,-unexported_symbol,'__ZT?NSt3__1*basic_*stream*' -Wl,-unexported_symbol,'__ZT?NSt3__1*basic_*buf*')
    else
        own=("$here/sources/TsumugiPortReferences.S" "${own[@]}")
    fi
    [ "$chip" = arm64 ] || own+=(-mno-outline)

    mkdir -p "$work/libraries/$system" "$work/symbols/$system"
    xcrun -sdk iphoneos clang++ -target "$chip-apple-ios$system.0" -dynamiclib -O3 -flto=thin -stdlib=libc++ -fobjc-link-runtime \
        -filelist "$work/$chip/JavaScriptCore.build/Release-iphoneos/JavaScriptCore.build/Objects-normal/$chip/JavaScriptCore.LinkFileList" "$work/exceptions/MachExceptionsServer.$chip.o" \
        -Wl,-force_load,"$products/libJavaScriptCore.a" -Wl,-force_load,"$products/libWTF.a" -Wl,-force_load,"$products/libbmalloc.a" -Wl,-load_hidden,"$products/libpas.a" \
        "${own[@]}" -licucore -framework Security -Wl,-unexported_symbols_list,"$work/source/Source/JavaScriptCore/unexported-libc++.txt" \
        -Wl,-dead_strip -Wl,-no_inits -Wl,-cache_path_lto,"$work/$chip/LTOCache" -Wl,-source_version,$version \
        -install_name @loader_path/TsumugiJavaScriptCore.dylib -compatibility_version 1 -current_version 1 \
        -o "$work/symbols/$system/TsumugiJavaScriptCore.$chip.dylib"

    xcrun strip -Sx "$work/symbols/$system/TsumugiJavaScriptCore.$chip.dylib" -o "$file"
}

link_all() {
    local system chip log=$work/logs/link.log
    if ! is_done source "$(source_state)" || ! is_done arm64 "$(compiled_state arm64)" || ! is_done arm64e "$(compiled_state arm64e)"; then
        echo "$work is missing or outdated, run build.sh without a word"
        exit 1
    fi

    for system in 14 16; do
        for chip in arm64 arm64e; do
            logged link link_library $system $chip

            # The objects are the same for both, so the library for iOS 14 always gets this one.
            ! grep -i warning "$log" | grep -v "was built for newer 'iOS' version (16.0) than being linked (14.0)" || exit 1
        done
    done
    echo "linked"
}

steps=("$@")
[ $# -gt 0 ] || steps=(source compile link check)
for step in "${steps[@]}"; do
    case $step in
        source) make_source ;;
        compile) compile ;;
        link) link_all ;;
        check) python3 "$here/tools/check.py" "$work/libraries" "$converted" ;;
        *) echo "there is no step $step"; exit 2 ;;
    esac
done
