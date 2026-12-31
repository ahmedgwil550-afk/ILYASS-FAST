#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
VEHICLES="$ROOT/godot/assets/vehicles"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

mkdir -p "$VEHICLES"

# Download the exact asset name published in the GitHub Release.
curl -fL --retry 3 \
  "https://github.com/ahmedgwil550-afk/ILYASS-FAST/releases/download/Mercedes/mercedes-amg-gt3-red-bull-racing.zip" \
  -o "$TMP/mercedes.zip"
mkdir -p "$TMP/mercedes"
unzip -oq "$TMP/mercedes.zip" -d "$TMP/mercedes"
MERCEDES_GLB="$(find "$TMP/mercedes" -type f -iname '*.glb' -print -quit)"
if [[ -z "$MERCEDES_GLB" ]]; then
  echo "Mercedes archive did not contain a GLB model." >&2
  exit 1
fi
cp "$MERCEDES_GLB" "$VEHICLES/mercedes_benz_amg_gt3_red_bull.glb"
test -s "$VEHICLES/mercedes_benz_amg_gt3_red_bull.glb"

# Download both FBX archives, then replace their extracted asset folders.
curl -fL --retry 3 \
  "https://github.com/ahmedgwil550-afk/ILYASS-FAST/releases/download/Mercedes/bugatti-veyron-racing-car-unityunreal.zip" \
  -o "$TMP/bugatti.zip"
curl -fL --retry 3 \
  "https://github.com/ahmedgwil550-afk/ILYASS-FAST/releases/download/Mercedes/ford-gt-xrs-turbo-racing-car-3d-model.zip" \
  -o "$TMP/ford.zip"

rm -rf "$VEHICLES/bugatti" "$VEHICLES/ford"
mkdir -p "$VEHICLES/bugatti" "$VEHICLES/ford"
unzip -oq "$TMP/bugatti.zip" -d "$VEHICLES/bugatti"
unzip -oq "$TMP/ford.zip" -d "$VEHICLES/ford"

test -s "$VEHICLES/bugatti/source/Bugatti.fbx"
test -s "$VEHICLES/ford/source/FortGT.fbx"

echo "All three vehicle archives downloaded and extracted successfully."
