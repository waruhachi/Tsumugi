#!/bin/bash
# usage: test-settings-tool.sh   checks on this Mac which apps may save settings
set -euo pipefail
cd "$(dirname "$0")/.."
build=$PWD/build/tests/settings-tool
rm -rf "$build"
mkdir -p "$build/real/Applications"

# The jailbreak's folder is a link on rootless.
ln -s real "$build/jb"

xcrun clang -fobjc-arc -Wall -Wextra -Itests/SettingsTool "-DTSUMUGI_TEST_ROOT=\"$build/jb\"" -framework Foundation -framework CFNetwork SettingsTool/main.m Shared/TsumugiSettings/*.m -o "$build/tool"
xcrun clang -fobjc-arc -Wall -Wextra -framework Foundation tests/SettingsTool/main.m -o "$build/app"

failed=0
# usage: check ANSWER PATH [BUNDLE ID]   starts the tool from an app at this path
check() {
    local wanted=$1 path=$build/real/$2 identifier=${3:-} answer=0
    mkdir -p "$(dirname "$path")"
    cp "$build/app" "$path"
    [ -z "$identifier" ] || plutil -create xml1 "$(dirname "$path")/Info.plist"
    [ -z "$identifier" ] || plutil -insert CFBundleIdentifier -string "$identifier" "$(dirname "$path")/Info.plist"

    "$path" "$build/tool" < /dev/null || answer=$?
    [ $answer = "$wanted" ] || { echo "$2 ($identifier): answer $answer instead of $wanted"; failed=1; }
}

# The tool can't become root here, so 3 means that it would have saved. 2 means that it refused.
check 3 Applications/Preferences.app/Preferences com.apple.Preferences
check 3 Applications/TweakSettings.app/TweakSettings com.example.tweaksettings
check 2 Applications/MobileSafari.app/MobileSafari com.apple.mobilesafari
check 2 Applications/Renamed.app/Renamed COM.Apple.mobilesafari
check 2 Applications/Unnamed.app/Unnamed
check 2 Applications/Outer.app/PlugIns/Inner.appex/Inner com.example.inner
check 2 Applications/Loose com.example.loose
check 2 ApplicationsToo/App.app/App com.example.app
check 2 containers/Bundle/Application/1234/App.app/App com.example.app

[ $failed = 0 ] && echo "settings tool: all checks passed"
exit $failed
