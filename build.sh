#!/bin/sh
# Builds Snow.app in this folder.
set -e
cd "$(dirname "$0")"
mkdir -p Snow.app/Contents/MacOS
cat > Snow.app/Contents/Info.plist <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>Snow</string>
<key>CFBundleIdentifier</key><string>local.snowmacos</string>
<key>CFBundleName</key><string>Snow</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>1.0</string>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>LSUIElement</key><true/>
</dict></plist>
PLIST
# Universal binary: Apple Silicon and Intel, compiled side by side.
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
swiftc -O -swift-version 5 -target arm64-apple-macosx14.0 main.swift -o "$TMP/arm64" & A=$!
swiftc -O -swift-version 5 -target x86_64-apple-macosx14.0 main.swift -o "$TMP/x86_64" & B=$!
wait $A
wait $B
lipo -create "$TMP/arm64" "$TMP/x86_64" -output "$TMP/Snow"
strip -S -x "$TMP/Snow"
mv -f "$TMP/Snow" Snow.app/Contents/MacOS/Snow
codesign --force --sign - Snow.app
rm -f Snow.zip
ditto -c -k --norsrc --keepParent Snow.app Snow.zip
echo "Built Snow.app and Snow.zip"
