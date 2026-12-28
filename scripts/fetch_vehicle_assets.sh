#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
VEHICLES="$ROOT/godot/assets/vehicles"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

mkdir -p "$VEHICLES/bugatti" "$VEHICLES/ford"

curl -L --fail --retry 3 \
  "https://github.com/ahmedgwil550-afk/ILYASS-FAST/releases/download/Mercedes/bugatti-veyron-racing-car-unityunreal.zip" \
  -o "$TMP/bugatti.zip"
curl -L --fail --retry 3 \
  "https://github.com/ahmedgwil550-afk/ILYASS-FAST/releases/download/Mercedes/ford-gt-xrs-turbo-racing-car-3d-model.zip" \
  -o "$TMP/ford.zip"

rm -rf "$VEHICLES/bugatti" "$VEHICLES/ford"
mkdir -p "$VEHICLES/bugatti" "$VEHICLES/ford"
unzip -oq "$TMP/bugatti.zip" -d "$VEHICLES/bugatti"
unzip -oq "$TMP/ford.zip" -d "$VEHICLES/ford"

test -f "$VEHICLES/bugatti/source/Bugatti.fbx"
test -f "$VEHICLES/ford/source/FortGT.fbx"
echo "Downloaded Bugatti and Ford FBX models with their original texture folders."
