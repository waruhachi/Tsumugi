#!/bin/bash
# usage: test-choicy.sh   checks on this Mac when Choicy's settings keep Tsumugi off
set -euo pipefail
cd "$(dirname "$0")/.."
build=$PWD/build/tests/choicy
rm -rf "$build"
mkdir -p "$build/root/Library/MobileSubstrate/DynamicLibraries" "$build/root/var/mobile/Library/Preferences"
touch "$build/root/Library/MobileSubstrate/DynamicLibraries/   Choicy.dylib"

xcrun clang -fobjc-arc -Wall -Wextra -Itests/SettingsTool "-DTSUMUGI_TEST_ROOT=\"$build/root\"" -framework Foundation tests/Choicy/main.m Shared/TsumugiSettings/TsumugiChoicy.m -o "$build/choicy"
"$build/choicy"
