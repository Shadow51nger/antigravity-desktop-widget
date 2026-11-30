#!/usr/bin/env bash
set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "$0")" && pwd)"
APP_NAME="AntigravityUsageWidget"
INSTALL_DIR="${INSTALL_DIR:-$HOME/Applications}"
APP_BUNDLE="$INSTALL_DIR/${APP_NAME}.app"
CONTENTS_DIR="$APP_BUNDLE/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"
RESOURCES_DIR="$CONTENTS_DIR/Resources"

ARCH="$(uname -m)"
if [[ "$ARCH" == "arm64" ]]; then
  TARGET="${SWIFT_TARGET:-arm64-apple-macosx14.0}"
else
  TARGET="${SWIFT_TARGET:-x86_64-apple-macosx14.0}"
fi

mkdir -p "$MACOS_DIR" "$RESOURCES_DIR"

echo "Compiling $APP_NAME for $TARGET..."
swiftc \
  -O \
  -parse-as-library \
  -target "$TARGET" \
  -framework AppKit \
  -framework SwiftUI \
  -framework Combine \
  -framework CoreGraphics \
  "$PROJECT_DIR/Sources/UsageModel.swift" \
  "$PROJECT_DIR/Sources/TranscriptScanner.swift" \
  "$PROJECT_DIR/Sources/UsageStore.swift" \
  "$PROJECT_DIR/Sources/DesktopWidgetView.swift" \
  "$PROJECT_DIR/Sources/MenuBarPopoverView.swift" \
  "$PROJECT_DIR/Sources/AppDelegate.swift" \
  -o "$MACOS_DIR/$APP_NAME"

cat > "$CONTENTS_DIR/Info.plist" << 'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>zh_CN</string>
    <key>CFBundleExecutable</key>
    <string>AntigravityUsageWidget</string>
    <key>CFBundleIdentifier</key>
    <string>com.local.antigravity-usage-widget</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>Antigravity Usage Widget</string>
    <key>CFBundleDisplayName</key>
    <string>Antigravity 用量小组件</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>1.0.0</string>
    <key>CFBundleVersion</key>
    <string>1</string>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>LSUIElement</key>
    <true/>
    <key>NSHighResolutionCapable</key>
    <true/>
</dict>
</plist>
EOF

codesign --force --deep --sign - "$APP_BUNDLE" >/dev/null 2>&1 || true

echo "Built and installed: $APP_BUNDLE"
echo "Run: open \"$APP_BUNDLE\""
