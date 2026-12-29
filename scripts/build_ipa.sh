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
rm -rf dist/ILYASS-FAST-ios.zip dist/xcode dist/derived dist/Payload dist/ILYASS-FAST.ipa
"$GODOT_BIN" --headless --path godot --export-release "iOS" "$ROOT/dist/ILYASS-FAST-ios.zip"
test -s dist/ILYASS-FAST-ios.zip
mkdir -p dist/xcode
unzip -q dist/ILYASS-FAST-ios.zip -d dist/xcode

XCODEPROJ="$(find dist/xcode -maxdepth 4 -name '*.xcodeproj' -print -quit)"
if [[ -z "$XCODEPROJ" ]]; then
  echo "Godot iOS export did not produce an Xcode project." >&2
  find dist/xcode -maxdepth 3 -type f -print
  exit 1
fi
SCHEME="$(xcodebuild -list -project "$XCODEPROJ" 2>/dev/null | awk '/Schemes:/{getline; sub(/^[[:space:]]+/, ""); print; exit}')"
if [[ -z "$SCHEME" ]]; then
  echo "Could not detect the exported Xcode scheme." >&2
  exit 1
fi

xcodebuild -project "$XCODEPROJ" -scheme "$SCHEME" -configuration Release \
  -sdk iphoneos -destination 'generic/platform=iOS' \
  -derivedDataPath "$ROOT/dist/derived" CODE_SIGNING_ALLOWED=NO build

APP_PATH="$(find dist/derived/Build/Products/Release-iphoneos -maxdepth 1 -name '*.app' -print -quit)"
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
