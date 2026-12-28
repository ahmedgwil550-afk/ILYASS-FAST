#!/bin/bash
# Builds dist/ILYASS-FAST.ipa on macOS. The app is ad-hoc signed:
# Sideloadly or AltStore re-signs it with your own Apple ID on install.
set -euo pipefail
cd "$(dirname "$0")/.."

APP=dist/Payload/ILYASSFAST.app
rm -rf dist/Payload dist/ILYASS-FAST.ipa
mkdir -p "$APP"

xcrun --sdk iphoneos swiftc -target arm64-apple-ios16.0 -sdk "$(xcrun --sdk iphoneos --show-sdk-path)" \
  -O -parse-as-library -module-name ILYASSFAST ios/main.swift -o "$APP/ILYASSFAST"
cp ios/Info.plist "$APP/Info.plist"
cp -R web "$APP/web"
printf 'APPL????' > "$APP/PkgInfo"

WORK=$(mktemp -d)
mkdir -p "$WORK/Assets.xcassets/AppIcon.appiconset"
cp ios/icon-1024.png "$WORK/Assets.xcassets/AppIcon.appiconset/"
cat > "$WORK/Assets.xcassets/AppIcon.appiconset/Contents.json" <<'JSON'
{"images":[{"filename":"icon-1024.png","idiom":"universal","platform":"ios","size":"1024x1024"}],"info":{"author":"xcode","version":1}}
JSON
xcrun actool "$WORK/Assets.xcassets" --compile "$APP" --platform iphoneos --minimum-deployment-target 16.0 \
  --app-icon AppIcon --target-device iphone --target-device ipad --output-partial-info-plist "$WORK/icons.plist" >/dev/null
/usr/libexec/PlistBuddy -c "Merge $WORK/icons.plist" "$APP/Info.plist"

codesign --force --sign - "$APP"
(cd dist && zip -qry ILYASS-FAST.ipa Payload)
ls -lh dist/ILYASS-FAST.ipa
