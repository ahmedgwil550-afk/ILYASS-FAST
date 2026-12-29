#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

GODOT_BIN="$(printenv GODOT_BIN || true)"
if [[ -z "$GODOT_BIN" || ! -x "$GODOT_BIN" ]]; then
  echo "GODOT_BIN must point to the Godot 4.8 editor executable." >&2
  exit 1
fi
command -v xcodebuild >/dev/null || {
  echo "Xcode command line tools are required." >&2
  exit 1
}

# iOS export requires ETC2/ASTC and must export the Xcode project only.
# Godot must not start its own signed XCArchive step: the pipeline creates
# an unsigned .app with xcodebuild below.
if ! grep -Fqx 'textures/vram_compression/import_etc2_astc=true' godot/project.godot; then
  echo "ETC2/ASTC texture import must be enabled in godot/project.godot for iOS export." >&2
  exit 1
fi
if ! grep -Fqx 'application/export_project_only=true' godot/export_presets.cfg; then
  echo "The iOS preset must export the Xcode project only; automatic IPA archiving causes signing conflicts." >&2
  exit 1
fi

# Build from the native Godot project and bundle the three vehicle archives.
bash scripts/fetch_vehicle_assets.sh
"$GODOT_BIN" --headless --editor --path godot --quit

mkdir -p dist
rm -rf dist/ILYASS-FAST-ios.zip dist/xcode dist/derived dist/Payload dist/ILYASS-FAST.ipa dist/ILYASS-FAST-Godot-iOS.zip
"$GODOT_BIN" --headless --path godot --export-release "iOS" "$ROOT/dist/ILYASS-FAST-ios.zip"
test -s dist/ILYASS-FAST-ios.zip
unzip -tq dist/ILYASS-FAST-ios.zip

mkdir -p dist/xcode
unzip -q dist/ILYASS-FAST-ios.zip -d dist/xcode
XCODEPROJ="$(find dist/xcode -maxdepth 4 -name '*.xcodeproj' -print -quit)"
if [[ -z "$XCODEPROJ" ]]; then
  echo "Godot iOS export did not produce an Xcode project." >&2
  find dist/xcode -maxdepth 3 -type f -print
  exit 1
fi

XCODE_LIST="$(xcodebuild -list -json -project "$XCODEPROJ" 2>/dev/null)"
SCHEME="$(printf '%s\n' "$XCODE_LIST" | python3 -c 'import json,sys; p=json.load(sys.stdin).get("project", {}); s=p.get("schemes", []); print(s[0] if s else "")')"
if [[ -z "$SCHEME" ]]; then
  echo "Could not detect the exported Xcode scheme." >&2
  exit 1
fi

# Override all signing-related Xcode settings. This build is intentionally
# unsigned; a valid Apple development identity is required only at install time.
xcodebuild -project "$XCODEPROJ" -scheme "$SCHEME" -configuration Release -sdk iphoneos \
  -destination 'generic/platform=iOS' -derivedDataPath "$ROOT/dist/derived" \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" build

APP_PATH="$(find dist/derived/Build/Products/Release-iphoneos -maxdepth 1 -name '*.app' -print -quit)"
if [[ -z "$APP_PATH" ]]; then
  echo "Xcode completed without producing an iOS app bundle." >&2
  exit 1
fi

mkdir -p dist/Payload
cp -R "$APP_PATH" dist/Payload/
(cd dist && /usr/bin/zip -qry ILYASS-FAST.ipa Payload)
test -s dist/ILYASS-FAST.ipa

cat > dist/INSTALLATION.txt <<'INSTALL_EOF'
ILYASS-FAST — Godot iOS build

Contents:
- ILYASS-FAST.ipa: unsigned iOS application package built from the Godot project.
- The IPA is not signed and cannot be installed directly as-is.
- Sign it with a valid Apple development signing identity before installing on a device.
- All Godot game assets, including the three vehicle models, are bundled into the exported app.

Build output: dist/ILYASS-FAST.ipa
INSTALL_EOF

(cd dist && /usr/bin/zip -qry ILYASS-FAST-Godot-iOS.zip ILYASS-FAST.ipa INSTALLATION.txt)
test -s dist/ILYASS-FAST-Godot-iOS.zip

echo "Unsigned Godot iOS outputs created:"
ls -lh dist/ILYASS-FAST.ipa dist/ILYASS-FAST-Godot-iOS.zip
