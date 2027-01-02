#!/bin/bash
# usage: test-notifications.sh   checks on this Mac that messages to iOS's program for notifications are translated into the older format and back
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build/tests

xcrun clang -fobjc-arc -fsanitize=address,undefined -Wall -Wextra -framework Foundation tests/Notifications/main.m Support/TsumugiSupport/TsumugiNotifications.m -o build/tests/notifications
build/tests/notifications
