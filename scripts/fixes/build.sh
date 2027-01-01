#!/bin/bash
# usage: build.sh [source|headers|compile|add]...   puts our fixes into the converted WebCore, WebKit and ANGLE in build/libraries; without a word it does all four steps, and it skips what is done already
# usage: build.sh lists [LIBRARY]...   after a change to a patch: works out again which functions to replace, and checks them. The first time it compiles the whole library.
# WEBKIT_SOURCE is a checkout of the tag to use instead of a download. FIXES_FOLDER and LIBRARIES_FOLDER replace build/fixes and build/libraries. CORES is how many files to compile at the same time.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
project=$(cd "$here/../.." && pwd)

tag=WebKit-7618.3.11.10.5
work=${FIXES_FOLDER:-$project/build/fixes}
converted=${LIBRARIES_FOLDER:-$project/build/libraries}
products=$work/products/Release-iphoneos
cores=${CORES:-$(($(sysctl -n hw.ncpu) * 3 / 4))}
libraries=(WebCore WebKit ANGLE)
export FIXES_FOLDER=$work PYTHONDONTWRITEBYTECODE=1
mkdir -p "$work/logs"

webrtc=Source/ThirdParty/libwebrtc/Source
needed=(
    Configurations Tools/ccache
    Source/bmalloc Source/WTF Source/JavaScriptCore Source/WebCore Source/WebKit Source/WebGPU Source/WebKitLegacy
    Source/ThirdParty/ANGLE $webrtc/webrtc $webrtc/third_party/abseil-cpp
    $webrtc/third_party/libwebm/common $webrtc/third_party/libwebm/webm_parser/include
)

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

make_original() {
    local state checkout=${WEBKIT_SOURCE:-$work/checkout} folder
    state="$tag $(fingerprint "$here/patches/build.patch")"
    ! is_done original "$state" || return 0

    [ -n "${WEBKIT_SOURCE:-}" ] || download
    rm -rf "$work/original" "$work/fixed.done"
    for folder in "${needed[@]}"; do
        mkdir -p "$work/original/$(dirname "$folder")"
        cp -Rc "$checkout/$folder" "$work/original/$folder"
    done
    patch --quiet -p1 -d "$work/original" < "$here/patches/build.patch"
    echo "$state" > "$work/original.done"
}

make_fixed() {
    local state name
    state=$(fingerprint "$here/patches" "$here/sources")
    ! is_done fixed "$state" || return 0

    rm -rf "$work/fixed"
    cp -Rc "$work/original" "$work/fixed"
    for name in "${libraries[@]}"; do
        patch --quiet -p1 -d "$work/fixed" < "$here/patches/$name.patch"
    done
    cp -R "$here/sources/" "$work/fixed/Source/"
    echo "$state" > "$work/fixed.done"
}

make_source() {
    make_original
    make_fixed
    echo "source is ready"
}

xcode() {
    local name=$1
    shift

    (cd "$work/original/Source/$name" && logged "$name" nice -n 15 xcodebuild "$@" -project "$name.xcodeproj" -jobs "$cores" -configuration Release -sdk iphoneos \
        ARCHS=arm64 ONLY_ACTIVE_ARCH=NO IPHONEOS_DEPLOYMENT_TARGET=17.0 SYMROOT="$work/products" OBJROOT="$work/products" \
        CODE_SIGNING_ALLOWED=NO SUPPORTS_TEXT_BASED_API=NO COMPILER_INDEX_STORE_ENABLE=NO)
}

# Apple's build has touch events, which add names to the lists of CSS properties and values.
make_css_lists() {
    local sdk css=$work/original/Source/WebCore/css defines gperf
    sdk=$(xcrun --sdk iphoneos --show-sdk-path)
    gperf=$(xcrun -f gperf)

    defines=$(xcrun clang -x c++ -std=c++2a -Os -isysroot "$sdk" -target arm64-apple-ios17.0 -I"$products/usr/local/include" -isystem "$here/headers/system" \
        -DNDEBUG -DBUILDING_WEBKIT -DENABLE_TOUCH_EVENTS=1 -DENABLE_IOS_TOUCH_EVENTS=1 -DENABLE_IOS_GESTURE_EVENTS=1 -E -P -dM -include wtf/Platform.h /dev/null |
        sed -nE 's/^#define ((HAVE_|USE_|ENABLE_|WTF_PLATFORM_)[A-Za-z0-9_]+) 1$/\1/p' | tr '\n' ' ')

    cd "$products/DerivedSources/WebCore"
    cat "$css/CSSProperties.json" > CSSProperties.json
    python3 "$css/process-css-properties.py" --gperf-executable "$gperf" --defines "$defines"
    cat "$css/CSSValueKeywords.in" "$css/SVGCSSValueKeywords.in" > CSSValueKeywords.in
    python3 "$css/process-css-values.py" --gperf-executable "$gperf" --defines "$defines"
}

# WebKit's messages between processes, its settings and the automation protocol are written by scripts.
make_webkit_files() {
    local source=$work/original/Source inputs=$work/generated/inputs
    mkdir -p "$inputs" "$work/generated/original"
    find "$source/WebCore" "$products/DerivedSources/WebCore" \( -name '*.serialization.in' -o -name '*.messages.in' \) -exec ln -sf {} "$inputs/" \;

    cd "$work/generated/original"
    nice -n 15 make -r -j "$cores" -f "$source/WebKit/DerivedSources.make" \
        WebKit2="$source/WebKit" WebCorePrivateHeaders="$inputs" JavaScriptCore_SCRIPTS_DIR="$source/JavaScriptCore/Scripts" WTF_BUILD_SCRIPTS_DIR="$source/WTF/Scripts" \
        SDK_NAME=iphoneos SDKROOT="$(xcrun --sdk iphoneos --show-sdk-path)" ARCHS=arm64 CC='xcrun clang' \
        LLVM_TARGET_TRIPLE_VENDOR=apple LLVM_TARGET_TRIPLE_OS_VERSION=ios17.0 LLVM_TARGET_TRIPLE_SUFFIX= \
        BUILT_PRODUCTS_DIR="$products" WK_LIBRARY_HEADERS_FOLDER_PATH=/usr/local/include HEADER_SEARCH_PATHS="$products/usr/local/include $here/headers/system" \
        GCC_PREPROCESSOR_DEFINITIONS='ENABLE_TOUCH_EVENTS=1 ENABLE_IOS_TOUCH_EVENTS=1 ENABLE_IOS_GESTURE_EVENTS=1 ENABLE_PDF_PLUGIN=1' \
        MessageNames.h WebPreferencesDefinitions.h GeneratedSerializers.h WebAutomationSessionProxyScriptSource.h
    python3 "$source/JavaScriptCore/inspector/scripts/generate-inspector-protocol-bindings.py" --framework WebKit --backend --outputDir . "$source/WebKit/UIProcess/Automation/Automation.json"
}

link_headers() {
    local tree=$1 source=$work/$1/Source linked=$work/headers/$1
    local other=(gtk glib wpe win soup curl unix cairo skia generic playstation libwpe WPEPlatform)

    python3 "$here/tools/link_headers.py" "$source/WebCore" "$linked/WebCore" PAL test "${other[@]}"
    ln -sf "$products"/DerivedSources/WebCore/*.h "$linked/WebCore/"
    python3 "$here/tools/link_headers.py" "$source/WebKit" "$linked/WebKit" "$source/WebKit/Shared/API/Cocoa/WebKitLegacy.h" "${other[@]}"
    ln -sf "$work"/generated/original/*.h "$linked/WebKit/"
}

link_common_headers() {
    local angle=$work/original/Source/ThirdParty/ANGLE common=$work/headers/common
    mkdir -p "$common/angle" "$common/WebKit"

    python3 "$here/tools/link_headers.py" "$angle/include" "$common/ANGLE" "$angle/include/GLES/egl.h"
    python3 "$here/tools/link_headers.py" "$angle/src/libGLESv2" "$common/ANGLE"
    ln -sf "$angle"/include/{GLES,GLES2,GLES3,EGL,KHR,export.h} "$common/angle/"
    ln -sfn "$work/original/$webrtc/third_party/libwebm/common" "$common/webm"
    ln -sfn "$work/original/$webrtc/webrtc" "$common/webrtc"
    ln -sfn "$work/original/Source/WebGPU/WebGPU" "$common/WebGPU"
    ln -sfn "$(xcrun --sdk macosx --show-sdk-path)/usr/include/libxslt" "$common/libxslt"
    ln -sf "$work/original/Source/WebKitLegacy/mac/WebView/WebFeature.h" "$common/WebKit/"
}

precompile() {
    printf '%s\n' {arm64,arm64e}\ "$1"/{WebCore,WebKit}/precompiled.{cpp,mm} | xargs -P "$cores" -L 1 "$here/compile.sh"
}

make_original_headers() {
    local state name
    state=$({
        cat "$work/original.done" "$here/compile.sh" "$here/tools/link_headers.py" "$here/functions/extra-headers.txt"
        declare -f xcode make_css_lists make_webkit_files link_headers link_common_headers precompile make_original_headers
        fingerprint "$here/headers"
        xcodebuild -version
    } | shasum -a 256)
    ! is_done original-headers "$state" || return 0

    rm -rf "$work"/{products,installed,generated,headers,precompiled,objects,fixed-headers.done}
    for name in bmalloc WTF JavaScriptCore; do
        xcode $name installhdrs -target $name DSTROOT="$work/installed"
        cp -R "$work/installed/usr" "$products/"
    done
    xcode WebCore build -target 'Derived Sources'

    logged css-lists make_css_lists
    logged webkit-files make_webkit_files
    logged common-headers link_common_headers
    logged original-headers link_headers original
    precompile original
    echo "$state" > "$work/original-headers.done"
}

make_fixed_headers() {
    local state
    state=$(cat "$work/original-headers.done" "$work/fixed.done")
    ! is_done fixed-headers "$state" || return 0

    rm -rf "$work"/{generated,headers}/fixed "$work"/{precompiled,objects}/*/fixed
    logged fixed-headers link_headers fixed

    # only the sources: a second copy of the headers would be included next to the first one
    mkdir -p "$work/generated/fixed"
    cp -c "$work"/generated/original/*.cpp "$work/generated/fixed/"
    patch --quiet -p1 -d "$work/generated/fixed" < "$here/patches/WebKit-generated.patch"

    precompile fixed
    echo "$state" > "$work/fixed-headers.done"
}

make_headers() {
    make_original_headers
    make_fixed_headers
    echo "headers are ready"
}

# compiles the "CHIP SOURCE" lines it reads, unless that is done already
compile_missing() {
    local chip source
    while read -r chip source; do
        [ -e "$work/objects/$chip/$source.o" ] || echo "$chip $source"
    done | xargs -P "$cores" -L 1 "$here/compile.sh"
}

compile() {
    local chip
    for chip in arm64 arm64e; do
        awk -v chip=$chip '{ print chip, $3 }' "$here"/functions/*-$chip.txt | sort -u
    done | compile_missing
    echo "compiled"
}

# keeps the library as the converter made it, and finds the names of its functions
prepare() {
    local system=$1 library=$2 chip=$3 name file
    name=Tsumugi$library.$chip.dylib
    file=$converted/$system/$name

    # not grep -q: it ends early, otool then fails, and a library with our fixes would be kept as the converter's
    if ! otool -l "$file" | grep __TSUMUGI_FIX_D > /dev/null; then
        mkdir -p "$work/converted/$system"
        cp "$file" "$work/converted/$system/$name"
    fi
    python3 "$here/tools/apple_names.py" "$chip" "$work/converted/$system" "$work/names/$system" "$library" > /dev/null
}

add() {
    local system=$1 library=$2 chip=$3 name file fixed
    name=Tsumugi$library.$chip.dylib
    file=$converted/$system/$name
    fixed=$work/converted/$system/$library-$chip.fixed

    prepare "$system" "$library" "$chip"
    python3 "$here/tools/direct_fixes.py" "$library" "$work/converted/$system/$name" "$fixed"
    python3 "$here/tools/add_functions.py" "$library" "$chip" "$work/names/$system" "$work/objects" "$fixed" "$file.new"
    chmod 755 "$file.new"
    mv "$file.new" "$file"
    rm "$fixed"
}

add_all() {
    export -f prepare add
    export here work converted
    printf '%s\n' {14,16}\ {WebCore,WebKit,ANGLE}\ {arm64,arm64e} | xargs -P 2 -L 1 bash -euc 'add "$@"' _
}

# A function that takes its arguments in another way than Apple's gets a copy of its own, and that can lead to more functions.
make_list() {
    local library=$1 chip result more=yes
    python3 "$here/tools/source_files.py" "$library" "$work" | sed 's/^/arm64 /' | compile_missing 2> /dev/null > "$work/logs/$library.log" ||
        echo "$(grep -c '^failed' "$work/logs/$library.log") files of $library don't compile on their own, so callers in them aren't found: $work/logs/$library.log"

    while [ $more = yes ]; do
        more=no
        python3 "$here/tools/find_functions.py" "$library" "$work"
        for chip in arm64 arm64e; do
            uv run --quiet --with capstone==5.0.9 python3 "$here/tools/check_arguments.py" "$library" $chip "$work" > "$work/logs/arguments-$library-$chip.log" 2>&1 &
        done

        # the jobs in the order they were started: %1 is arm64, %2 is arm64e
        for chip in 1 2; do
            result=0
            wait %$chip || result=$?
            [ $result != 3 ] || more=yes
            [ $result = 0 ] || [ $result = 3 ] || more=stop
        done
        cat "$work/logs/arguments-$library-arm64.log" "$work/logs/arguments-$library-arm64e.log"
        [ $more != stop ] || exit 1
    done
    python3 "$here/tools/check_pointers.py" "$library" "$work" "$converted/16/TsumugiWebRTC.arm64e.dylib"
}

if [ "${1:-}" = lists ]; then
    shift
    [ $# -gt 0 ] || set -- "${libraries[@]}"
    make_source
    make_headers
    for library in "${libraries[@]}"; do
        prepare 16 "$library" arm64
        prepare 16 "$library" arm64e
    done
    for library in "$@"; do
        make_list "$library"
    done
    exit
fi

steps=("$@")
[ $# -gt 0 ] || steps=(source headers compile add)
for step in "${steps[@]}"; do
    case $step in
        source) make_source ;;
        headers) make_headers ;;
        compile) compile ;;
        add) add_all ;;
        *) echo "there is no step $step"; exit 2 ;;
    esac
done
