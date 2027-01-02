#!/bin/bash
# usage: test-short-functions.sh   checks on this Mac that the copy of a short function does the same as the function
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build/tests

xcrun clang -fobjc-arc -Wall -Wextra -framework Foundation tests/ShortFunctions/main.m Shared/TsumugiSwitch/TsumugiShortFunctions.m -o build/tests/short-functions
build/tests/short-functions
