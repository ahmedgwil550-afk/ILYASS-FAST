#!/usr/bin/env bash
set -Eeuo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

on_error() {
  local status=$?
  echo "::error::build_ipa.sh failed at line ${BASH_LINENO[0]} (exit ${status}): ${BASH_COMMAND}" >&2
  exit "$status"
}
trap on_error ERR

GODOT_BIN="$(printenv GODOT_BIN || true)"
if [[ -z "$GODOT_BIN" || ! -x "$GODOT_BIN" ]]; then
  echo "GODOT_BIN must point to the Godot 4.8 editor executable." >&2
  exit 1
fi
command -v xcodebuild >/dev/null || {
  echo "Xcode command line tools are required." >&2
  exit 1
}

# iOS export requires ETC2/ASTC and a project-only export.
if ! grep -Fqx 'textures/vram_compression/import_etc2_astc=true' godot/project.godot; then
  echo "ETC2/ASTC texture import must be enabled in godot/project.godot for iOS export." >&2
  exit 1
fi
if ! grep -Fqx 'application/export_project_only=true' godot/export_presets.cfg; then
  echo "The iOS preset must export the Xcode project only." >&2
  exit 1
fi

# Download the three vehicle sources before import/export so the IPA is self-contained.
bash scripts/fetch_vehicle_assets.sh
"$GODOT_BIN" --headless --editor --path godot --quit

mkdir -p dist
rm -rf dist/ios-export dist/derived dist/Payload dist/ILYASS-FAST.ipa dist/ILYASS-FAST-Godot-iOS.zip
mkdir -p dist/ios-export

# With application/export_project_only=true, Godot writes an Xcode project
# directory. The CLI output argument is the project name/path, not a ZIP file.
IOS_PROJECT_NAME="ILYASS-FAST-ios"
IOS_PROJECT_OUTPUT="$ROOT/dist/ios-export/$IOS_PROJECT_NAME"
echo "Exporting Godot iOS project to: $IOS_PROJECT_OUTPUT"
"$GODOT_BIN" --headless --path godot --export-release "iOS" "$IOS_PROJECT_OUTPUT"

XCODEPROJ="$(find "$ROOT/dist/ios-export" -maxdepth 4 -type d -name '*.xcodeproj' -print -quit)"
if [[ -z "$XCODEPROJ" || ! -d "$XCODEPROJ" ]]; then
  echo "::error::Godot did not create an .xcodeproj directory. Export output contents:" >&2
  find "$ROOT/dist/ios-export" -maxdepth 4 -print >&2 || true
  exit 1
fi
echo "Found Xcode project: $XCODEPROJ"

# The exported scheme uses the Xcode project basename.
SCHEME="$(basename "$XCODEPROJ" .xcodeproj)"
echo "Inspecting Xcode project and scheme: $SCHEME"
xcodebuild -list -project "$XCODEPROJ"

# Build an unsigned device app. No Apple certificate or provisioning profile
# is supplied in CI, so every code-signing switch must remain disabled.
xcodebuild -project "$XCODEPROJ" -scheme "$SCHEME" -configuration Release -sdk iphoneos \
  -destination 'generic/platform=iOS' -derivedDataPath "$ROOT/dist/derived" \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" build

APP_PATH="$(find "$ROOT/dist/derived/Build/Products/Release-iphoneos" -maxdepth 1 -type d -name '*.app' -print -quit)"
if [[ -z "$APP_PATH" || ! -d "$APP_PATH" ]]; then
  echo "::error::Xcode completed without producing an iOS .app bundle." >&2
  find "$ROOT/dist/derived/Build/Products" -maxdepth 4 -print >&2 || true
  exit 1
fi

mkdir -p dist/Payload
cp -R "$APP_PATH" dist/Payload/
(cd dist && /usr/bin/zip -qry ILYASS-FAST.ipa Payload)
test -s dist/ILYASS-FAST.ipa
unzip -tq dist/ILYASS-FAST.ipa

cat > dist/INSTALLATION.txt <<'INSTALL_EOF'
ILYASS-FAST — Godot iOS build

Contents:
- ILYASS-FAST.ipa: unsigned iOS application package built from the Godot project.
- The IPA is not signed and cannot be installed directly as-is.
- Sign it with a valid Apple development signing identity before installing on a device.
- The Godot game content and the three vehicle models are bundled into the exported app.

Build output: dist/ILYASS-FAST.ipa
INSTALL_EOF

(cd dist && /usr/bin/zip -qry ILYASS-FAST-Godot-iOS.zip ILYASS-FAST.ipa INSTALLATION.txt)
test -s dist/ILYASS-FAST-Godot-iOS.zip
unzip -tq dist/ILYASS-FAST-Godot-iOS.zip

echo "Unsigned Godot iOS outputs created:"
ls -lh dist/ILYASS-FAST.ipa dist/ILYASS-FAST-Godot-iOS.zip
