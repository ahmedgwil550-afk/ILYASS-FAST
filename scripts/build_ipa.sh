#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

GODOT_BIN="${GODOT_BIN:-}"
if [[ -z "$GODOT_BIN" || ! -x "$GODOT_BIN" ]]; then
  echo "GODOT_BIN must point to the Godot 4.8 editor executable." >&2
  exit 1
fi
command -v xcodebuild >/dev/null || { echo "Xcode command line tools are required." >&2; exit 1; }

# The iOS package must contain the Godot game, not the old WebGL wrapper.
bash scripts/fetch_vehicle_assets.sh
bash scripts/fetch_addons.sh
# import twice: the first pass registers the native add-ons, the second uses them
"$GODOT_BIN" --headless --path godot --import || true
"$GODOT_BIN" --headless --path godot --import

mkdir -p dist
rm -rf dist/ios-export dist/derived dist/Payload dist/ILYASS-FAST.ipa
mkdir -p dist/ios-export
# The preset writes the Xcode project only; Xcode then builds it unsigned and
# Sideloadly / AltStore sign the IPA with the player's own Apple ID.
"$GODOT_BIN" --headless --path godot --export-release "iOS" "$ROOT/dist/ios-export/ILYASS-FAST-ios"

XCODEPROJ="$(find "$ROOT/dist/ios-export" -maxdepth 4 -type d -name '*.xcodeproj' -print -quit)"
if [[ -z "$XCODEPROJ" ]]; then
  echo "Godot iOS export did not produce an Xcode project." >&2
  find "$ROOT/dist/ios-export" -maxdepth 4 -print >&2
  exit 1
fi
SCHEME="$(basename "$XCODEPROJ" .xcodeproj)"

xcodebuild -project "$XCODEPROJ" -scheme "$SCHEME" -configuration Release \
  -sdk iphoneos -destination 'generic/platform=iOS' \
  -derivedDataPath "$ROOT/dist/derived" \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" build

APP_PATH="$(find "$ROOT/dist/derived/Build/Products/Release-iphoneos" -maxdepth 1 -name '*.app' -print -quit)"
if [[ -z "$APP_PATH" ]]; then
  echo "Xcode completed without producing an iOS app bundle." >&2
  exit 1
fi
mkdir -p dist/Payload
cp -R "$APP_PATH" dist/Payload/
(cd dist && /usr/bin/zip -qry ILYASS-FAST.ipa Payload)
test -s dist/ILYASS-FAST.ipa
echo "Unsigned Godot iOS package created:"
ls -lh dist/ILYASS-FAST.ipa
# what went into the app: binary, game pack and native add-on libraries
ls -lhR "$APP_PATH" | head -60
