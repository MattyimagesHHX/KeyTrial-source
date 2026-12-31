#!/bin/zsh
set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
cd "$PROJECT_DIR"

# Use the SDK supported by the installed Command Line Tools. Override for a full Xcode install.
BUILD_SDK="${KEYTRAIL_SDK:-/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk}"
if [[ ! -d "$BUILD_SDK" ]]; then BUILD_SDK="$(xcrun --show-sdk-path)"; fi
swift build -c release --build-system native --sdk "$BUILD_SDK"
BINARY_DIR="$(swift build -c release --build-system native --sdk "$BUILD_SDK" --show-bin-path)"

APP_DIR="$PROJECT_DIR/dist/KeyTrial.app"
mkdir -p "$APP_DIR/Contents/MacOS" "$APP_DIR/Contents/Resources" "$PROJECT_DIR/.build/KeyTrial.iconset"
cp "$BINARY_DIR/KeyTrial" "$APP_DIR/Contents/MacOS/KeyTrial"
cp "$PROJECT_DIR/Info.plist" "$APP_DIR/Contents/Info.plist"
cp "$PROJECT_DIR/Resources/Brand/TSSWatermark.png" "$APP_DIR/Contents/Resources/TSSWatermark.png"
cp "$PROJECT_DIR/Resources/RESOURCES.md" "$APP_DIR/Contents/Resources/RESOURCES.md"
cp "$PROJECT_DIR/Resources/ACKNOWLEDGEMENTS.md" "$APP_DIR/Contents/Resources/ACKNOWLEDGEMENTS.md"
cp "$PROJECT_DIR/THIRD_PARTY_NOTICES.md" "$APP_DIR/Contents/Resources/THIRD_PARTY_NOTICES.md"
ditto "$PROJECT_DIR/Resources/Sounds" "$APP_DIR/Contents/Resources/Sounds"
cp "$PROJECT_DIR/Resources/KeyStats-LICENSE.txt" "$APP_DIR/Contents/Resources/KeyStats-LICENSE.txt"
swift -sdk "$BUILD_SDK" scripts/make-icon.swift "$PROJECT_DIR/Resources/KeyTrial.png"
cp "$PROJECT_DIR/Resources/KeyTrial.png" "$APP_DIR/Contents/Resources/KeyTrial.png"
for SIZE in 16 32 128 256 512; do
    sips -z "$SIZE" "$SIZE" "$PROJECT_DIR/Resources/KeyTrial.png" --out "$PROJECT_DIR/.build/KeyTrial.iconset/icon_${SIZE}x${SIZE}.png" >/dev/null
    DOUBLE=$((SIZE * 2))
    sips -z "$DOUBLE" "$DOUBLE" "$PROJECT_DIR/Resources/KeyTrial.png" --out "$PROJECT_DIR/.build/KeyTrial.iconset/icon_${SIZE}x${SIZE}@2x.png" >/dev/null
done
iconutil -c icns "$PROJECT_DIR/.build/KeyTrial.iconset" -o "$APP_DIR/Contents/Resources/KeyTrial.icns"
chmod +x "$APP_DIR/Contents/MacOS/KeyTrial"
codesign --force --sign - --identifier com.mattyimages.keytrail "$APP_DIR"
codesign --verify --deep --strict "$APP_DIR"
ditto -c -k --sequesterRsrc --keepParent "$APP_DIR" "$PROJECT_DIR/dist/KeyTrial-1.5.0-macos-arm64.zip"
echo "App: $APP_DIR"
echo "ZIP: $PROJECT_DIR/dist/KeyTrial-1.5.0-macos-arm64.zip"
