#!/bin/bash
# Builds Questline.app (release) and installs it in ~/Applications. Open it from Spotlight.
#   scripts/make-app.sh            build + install + launch
#   scripts/make-app.sh --no-open  build + install only
set -euo pipefail
cd "$(dirname "$0")/.."

APP="$HOME/Applications/Questline.app"
VERSION="0.4.0"

swift build -c release
BIN="$(swift build -c release --show-bin-path)/Questline"

# Quit a running copy (only the installed app or a swift-built Questline, matched by exact name).
pkill -x Questline 2>/dev/null && sleep 0.5 || true

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/Questline"
cp Sources/Questline/Resources/rook.png "$APP/Contents/Resources/rook.png"
cp Sources/Questline/Resources/rook.usdz Sources/Questline/Resources/rook-moves.json "$APP/Contents/Resources/"
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleName</key><string>Questline</string>
  <key>CFBundleDisplayName</key><string>Questline</string>
  <key>CFBundleIdentifier</key><string>com.gyroo.questline</string>
  <key>CFBundleExecutable</key><string>Questline</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>$VERSION</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSUIElement</key><true/>
  <key>NSHighResolutionCapable</key><true/>
  <key>CFBundleURLTypes</key><array><dict>
    <key>CFBundleURLName</key><string>com.gyroo.questline</string>
    <key>CFBundleURLSchemes</key><array><string>questline</string></array>
  </dict></array>
</dict></plist>
PLIST

# Same local certificate as Nova, so macOS remembers permissions across reinstalls; ad-hoc otherwise.
if security find-identity -p codesigning | grep -q "Nova Local Signing"; then
  codesign --force --sign "Nova Local Signing" "$APP"
else
  codesign --force --sign - "$APP"
fi
codesign --verify "$APP"
echo "Installed $APP"

[[ "${1:-}" == "--no-open" ]] || open "$APP"
