#!/bin/bash
# Builds FillTube.app next to this script.
set -e
cd "$(dirname "$0")"
APP="FillTube.app"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
swiftc -O FillTube.swift -o "$APP/Contents/MacOS/FillTube"

# App icon from icon.png
if [ -f icon.png ]; then
  ICONSET="$(mktemp -d)/FillTube.iconset"
  mkdir -p "$ICONSET"
  for s in 16 32 128 256 512; do
    sips -z $s $s icon.png --out "$ICONSET/icon_${s}x${s}.png" >/dev/null
    d=$((s*2))
    sips -z $d $d icon.png --out "$ICONSET/icon_${s}x${s}@2x.png" >/dev/null
  done
  iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/FillTube.icns"
fi

cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>FillTube</string>
  <key>CFBundleIdentifier</key><string>local.filltube</string>
  <key>CFBundleExecutable</key><string>FillTube</string>
  <key>CFBundleIconFile</key><string>FillTube</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleVersion</key><string>2</string>
  <key>LSMinimumSystemVersion</key><string>12.0</string>
  <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
PLIST
codesign --force --sign - "$APP" >/dev/null 2>&1 || true
echo "BUILD OK: $(pwd)/$APP"
