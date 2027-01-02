#!/bin/bash
# usage: apple.sh [arm64|arm64e]...   downloads the parts of iOS 17.7 that Tsumugi is made from into Inputs/, straight from Apple, and checks them; both chip types unless named, and it skips what is there already
# Each chip type downloads about 1 GB and needs up to 9 GB of room while it unpacks. 4 GB of that stay.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)/apple
mkdir -p "$here/../../Inputs"
cd "$here/../../Inputs"

# iPadOS 17.7.12 (21H472) for the iPad7,5, and iOS 17.7.2 (21H221) for the iPhone11,8, which only comes as an update file
arm64=https://updates.cdn-apple.com/2025SpringFCS/fullrestores/142-81490/56AE3A7E-FF33-449E-A895-28A179483909/iPad_64bit_TouchID_ASTC_17.7.12_21H472_Restore.ipsw
arm64e=https://updates.cdn-apple.com/2024FallFCS/patches/072-32750/50B5186C-824B-4121-9D1C-E9607EE6AA1F/com_apple_MobileAsset_SoftwareUpdate/4b6ad0a28188f94ebbbb37754f04c255fd185a3c.zip

work=$PWD/unpacking.$$
image=$work/system.dmg
mount=$work/mount
clean() {
    hdiutil detach -quiet "$mount" 2> /dev/null || true
    rm -rf "$work"
}
trap clean EXIT

download() {
    if [ "$1" = arm64 ]; then
        python3 "$here/zip_entry.py" $arm64 044-75414-046.dmg "$image"
    else
        python3 "$here/zip_entry.py" $arm64e AssetData/payloadv2/image_patches/cryptex-system-arm64e "$work/patch"
        python3 "$here/patch_image.py" "$work/patch" "$image"
        rm "$work/patch"
    fi
}

copy() {
    local list=$1 library=$mount/System/Library sum file name place
    while read -r sum file; do
        mkdir -p "$(dirname "$file")"
        name=${file#*/*/}
        case $file in
            resources/WebCore/*) place=PrivateFrameworks/WebCore.framework ;;
            resources/WebKit/LaBanquePostaleQuirks.js) place=PrivateFrameworks/WebKitLegacy.framework ;;
            resources/WebKit/*) place=Frameworks/WebKit.framework ;;
            *) place=Caches/com.apple.dyld name=$(basename "$file") ;;
        esac
        cp "$library/$place/$name" "$file"
    done < "$here/$list.sums"
}

check() {
    shasum -a 256 --check --quiet "$here/$1.sums"
}

for chip in "${@:-arm64}" $([ $# != 0 ] || echo arm64e); do
    if check "$chip" > /dev/null 2>&1; then
        echo "$chip is there"
        continue
    fi

    mkdir -p "$mount"
    download "$chip"
    hdiutil attach -quiet -readonly -nobrowse -mountpoint "$mount" "$image"
    copy "$chip"
    copy resources
    clean

    check "$chip"
    echo "$chip is there"
done

check resources
echo "the resource files are there"
