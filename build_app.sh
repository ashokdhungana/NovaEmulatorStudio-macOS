#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")"
swift build -c release

APP_DIR="NovaEmulator Studio.app"
rm -rf "$APP_DIR"
mkdir -p "$APP_DIR/Contents/MacOS" "$APP_DIR/Contents/Resources"

cp ".build/release/NovaEmulatorStudio" "$APP_DIR/Contents/MacOS/NovaEmulatorStudio"
cp "Resources/Info.plist" "$APP_DIR/Contents/Info.plist"

echo "Built $PWD/$APP_DIR"
