#!/bin/bash
set -euo pipefail

APP="Remote-bug.app"
swift test
swift build -c release

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
mkdir -p "$APP/Contents/Resources"
cp .build/release/Remote-bug "$APP/Contents/MacOS/"
cp assets/IME*.wav "$APP/Contents/Resources/"
cp Sources/IMECursor/Info.plist "$APP/Contents/"

echo "Built: $APP"
