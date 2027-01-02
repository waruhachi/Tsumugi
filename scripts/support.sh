#!/bin/bash
# usage: support.sh   builds our own libraries: TsumugiSupport for both library sets, in debug and release, and TsumugiOld, which holds what iOS 14 and 15 lack
# TsumugiSupport has ANGLE's Metal shaders in it, which are compiled for iOS 14 from the public source.
set -euo pipefail
cd "$(dirname "$0")/.."
headers=${THEOS:?set THEOS to the Theos folder}/vendor/include
sdk=$(xcrun -sdk iphoneos --show-sdk-path)
tag=$(sed -n 's/^tag=//p' scripts/fixes/build.sh)
shaders=build/shaders/$tag/angle.metallib
warnings=(-Wall -Wextra -Wno-unused-parameter '-Wno-#warnings')
missing=(-Wl,-U,_cccurve25519 -Wl,-U,_cced25519_make_key_pair -Wl,-U,_cced25519_make_pub -Wl,-U,_cced25519_sign -Wl,-U,_cced25519_verify -Wl,-U,_dyld_program_sdk_at_least -Wl,-U,_dyld_get_program_sdk_version -Wl,-U,_xpc_connection_get_pid -Wl,-U,_xpc_connection_set_bootstrap -Wl,-U,__CFBundleSetupXPCBootstrap -Wl,-U,_MGGetSInt32Answer)
frameworks=(-framework Foundation -framework CFNetwork -framework CoreFoundation -framework CoreVideo -framework QuartzCore -framework UIKit)

make_shaders() {
    local compiler file=Source/ThirdParty/ANGLE/src/libANGLE/renderer/metal/shaders/mtl_internal_shaders_autogen.metal
    [ ! -e "$shaders" ] || return 0
    curl -fsSL --retry 5 --create-dirs "https://raw.githubusercontent.com/WebKit/WebKit/$tag/$file" -o "build/shaders/$tag/$file"

    # The result names the path it was given, so that is the same everywhere. SDKROOT and xcrun would put the version of the SDK into it.
    compiler=$(xcrun -sdk iphoneos -f metal)
    (cd "build/shaders/$tag" && env -u SDKROOT "$compiler" -target air64-apple-ios14.0 -std=ios-metal2.3 -O2 "$file" -o angle.metallib)
}

support() {
    local system=$1 arch=$2 variant=$3 objects target flags
    target=(-isysroot "$sdk" -target "$arch-apple-ios$system.0")
    flags=(-O2 "${warnings[@]}" -fvisibility=hidden -DDEBUG=$([ $variant = debug ] && echo 1 || echo 0) "${target[@]}")
    objects=$(mktemp -d)

    xcrun clang++ "${flags[@]}" -fno-exceptions -Wno-implicit-exception-spec-mismatch -c Support/TsumugiSupport/TsumugiSupport.cpp -o "$objects/Support.o"
    for file in Support/TsumugiSupport/*.m Shared/TsumugiDevice/*.m Shared/TsumugiSettings/Tsumugi{Settings,Rules,Identity}.m; do xcrun clang "${flags[@]}" -idirafter "$headers" -fobjc-arc -c "$file" -o "$objects/$(basename "$file" .m).o"; done

    mkdir -p build/support/$system/$variant
    xcrun clang -dynamiclib "${target[@]}" "$objects"/*.o -lc++abi "${frameworks[@]}" "${missing[@]}" -Wl,-sectcreate,__TEXT,__shaders,"$shaders" -install_name @loader_path/TsumugiSupport.dylib -o build/support/$system/$variant/$arch.dylib
    python3 scripts/converter/class_data.py build/support/$system/$variant/$arch.dylib
    codesign -f -s - build/support/$system/$variant/$arch.dylib 2>/dev/null
    rm -rf "$objects"
}

old() {
    local arch=$1 objects target
    target=(-isysroot "$sdk" -target "$arch-apple-ios14.0")
    objects=$(mktemp -d)

    xcrun clang "${target[@]}" -c Support/TsumugiStandIns/TsumugiReferences.S -o "$objects/References.o"
    for file in Support/TsumugiStandIns/*.cpp; do xcrun clang++ "${target[@]}" -O2 -std=c++20 "${warnings[@]}" -D_LIBCPP_DISABLE_AVAILABILITY -fvisibility=default -c "$file" -o "$objects/$(basename "$file" .cpp).o"; done
    for file in Support/TsumugiStandIns/*.m; do xcrun clang "${target[@]}" -O2 "${warnings[@]}" -fobjc-arc -c "$file" -o "$objects/$(basename "$file" .m).o"; done

    mkdir -p build/libraries/14
    xcrun clang++ "${target[@]}" -dynamiclib "$objects"/*.o -framework Foundation -framework Security -framework CoreGraphics -framework CoreText -framework CoreVideo -framework UIKit -lAccessibility -licucore -Wl,-U,_FPFontCreateFontsFromData -install_name @loader_path/TsumugiOld.dylib -o build/libraries/14/TsumugiOld.$arch.dylib
    python3 scripts/converter/class_data.py build/libraries/14/TsumugiOld.$arch.dylib
    codesign -f -s - build/libraries/14/TsumugiOld.$arch.dylib 2>/dev/null
    rm -rf "$objects"
}

make_shaders
jobs=()
for arch in arm64 arm64e; do
    old $arch & jobs+=($!)
    for system in 14 16; do
        for variant in debug release; do support $system $arch $variant & jobs+=($!); done
    done
done
for job in "${jobs[@]}"; do wait "$job"; done

for system in 14 16; do
    mkdir -p build/libraries/$system
    for arch in arm64 arm64e; do cp build/support/$system/debug/$arch.dylib build/libraries/$system/TsumugiSupport.$arch.dylib; done
    for variant in debug release; do (cd build/support/$system/$variant && lipo -create arm64.dylib arm64e.dylib -output TsumugiSupport.dylib); done
done
