#!/bin/bash
# usage: draft.sh check|upload   "check" stops if the version can't be released, "upload" puts the packages from packages/ into a draft release on GitHub. Runs in GitHub's workflow.
set -euo pipefail
cd "$(dirname "$0")/.."
version=$(sed -n 's/^Version: //p' layout/DEBIAN/control)

# GitHub doesn't allow a ~ in a tag.
tag=${version//\~/-}

draft=$(gh release list --limit 1000 --json tagName,isDraft --jq ".[] | select(.tagName == \"$tag\") | .isDraft")
[ "$draft" != false ] || { echo "$tag is already released. Change the version in layout/DEBIAN/control first."; exit 1; }

case ${1:-} in
    check)
        [ "${GITHUB_REF_TYPE:-}" != tag ] || [ "$GITHUB_REF_NAME" = "$tag" ] || { echo "the tag is $GITHUB_REF_NAME, but layout/DEBIAN/control says $version"; exit 1; }
        echo "$tag can be released"
        ;;
    upload)
        packages=(packages/*_"$tag"_*.deb)
        [ ${#packages[@]} -eq 3 ] || { echo "expected three packages for $tag"; exit 1; }

        notes=$(mktemp)
        {
            echo "## Files"
            for package in "${packages[@]}"; do
                case $package in
                    *-arm.deb) scheme="Rootful (iphoneos-arm)" ;;
                    *-arm64.deb) scheme="Rootless (iphoneos-arm64)" ;;
                    *-arm64e.deb) scheme="Roothide (iphoneos-arm64e)" ;;
                esac
                printf '\n### %s\n* MD5: %s\n* SHA1: %s\n* SHA256: %s\n' "$scheme" "$(md5 -q "$package")" "$(shasum -a 1 "$package" | cut -d' ' -f1)" "$(shasum -a 256 "$package" | cut -d' ' -f1)"
            done
        } > "$notes"

        # A draft that is there already may have a text by hand, so only its files are replaced.
        if [ "$draft" = true ]; then
            gh release upload "$tag" "${packages[@]}" --clobber
        else
            gh release create "$tag" "${packages[@]}" --draft --title "Tsumugi v$version" --notes-file "$notes" --target "$GITHUB_SHA"
        fi
        cat "$notes"
        ;;
    *)
        sed -n 2p "$0"
        exit 2
        ;;
esac
