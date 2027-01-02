#!/bin/bash
# usage: test-kinds.sh   checks on this Mac which apps Tsumugi works in, and that it stays out of the ones nobody can do without
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build/tests

xcrun clang -fobjc-arc -Wall -Wextra -framework Foundation tests/Kinds/main.m Tweak/TsumugiKind/TsumugiKind.m -o build/tests/kinds
build/tests/kinds
