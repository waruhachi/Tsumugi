#!/bin/bash
# usage: test-app.sh   builds build/TsumugiTest.tipa, an ordinary app that uses the system's WebKit
set -euo pipefail
cd "$(dirname "$0")/.."
app=build/app/Payload/TsumugiTest.app
rm -rf build/app build/TsumugiTest.tipa && mkdir -p $app
xcrun -sdk iphoneos clang -fobjc-arc -Wall -target arm64-apple-ios16.0 Tests/App/main.m -framework UIKit -framework WebKit -framework SafariServices -framework Foundation -o $app/TsumugiTest
cp Tests/App/Info.plist Tests/App/page.html $app/
ldid -STests/App/entitlements.plist $app/TsumugiTest
(cd build/app && zip -q1r ../TsumugiTest.tipa Payload)
