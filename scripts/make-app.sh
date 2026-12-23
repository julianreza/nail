#!/usr/bin/env bash
# Membangun build/Nail.app. Hanya berjalan di macOS.
set -euo pipefail
cd "$(dirname "$0")/.."
swift build -c release --product NailApp
app=build/Nail.app
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$(swift build -c release --show-bin-path)/NailApp" "$app/Contents/MacOS/NailApp"
cp THIRD_PARTY_NOTICES.md "$app/Contents/Resources/"
cat > "$app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleName</key><string>Nail</string>
  <key>CFBundleDisplayName</key><string>Nail</string>
  <key>CFBundleIdentifier</key><string>com.julianreza.nail</string>
  <key>CFBundleExecutable</key><string>NailApp</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>0.1</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>CFBundleDevelopmentRegion</key><string>id</string>
  <key>LSMinimumSystemVersion</key><string>26.0</string>
  <key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST
codesign --sign - --force "$app"
echo "Jadi: $app"
