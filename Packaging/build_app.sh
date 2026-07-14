#!/bin/bash
# Assembles a real .app bundle around the SwiftPM-built executable so macOS
# (Automation/TCC, LSUIElement menu-bar behavior) treats it as a proper app
# instead of a raw, unsigned Mach-O binary.
set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CONFIG="${1:-debug}"

swift build --package-path "$PROJECT_DIR" -c "$CONFIG"

BIN_PATH="$PROJECT_DIR/.build/arm64-apple-macosx/$CONFIG/DesktopGravity"
APP_DIR="$PROJECT_DIR/.build/DesktopGravity.app"

rm -rf "$APP_DIR"
mkdir -p "$APP_DIR/Contents/MacOS"
cp "$BIN_PATH" "$APP_DIR/Contents/MacOS/DesktopGravity"
cp "$PROJECT_DIR/Packaging/Info.plist" "$APP_DIR/Contents/Info.plist"

codesign --force --deep --sign - "$APP_DIR"

echo "Built $APP_DIR"
