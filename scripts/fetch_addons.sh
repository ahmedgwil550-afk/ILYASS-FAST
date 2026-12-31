#!/usr/bin/env bash
# Downloads the three native add-ons and the Effekseer sample effects.
# They are large binaries, so they are fetched at build time, not committed.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
ADDONS="$ROOT/godot/addons"
EFFECTS="$ROOT/godot/effects"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

fetch() { # url name folder
  curl -fL --retry 4 --retry-delay 3 "$1" -o "$TMP/$2.zip"
  mkdir -p "$TMP/$2"
  unzip -oq "$TMP/$2.zip" -d "$TMP/$2"
  local source
  source="$(find "$TMP/$2" -type d -path "*addons/$3" -print | head -n 1)"
  if [[ -z "$source" ]]; then
    echo "Add-on folder $3 not found in $1" >&2
    exit 1
  fi
  rm -rf "${ADDONS:?}/$3"
  cp -R "$source" "$ADDONS/$3"
}

mkdir -p "$ADDONS"
fetch "https://github.com/TokisanGames/Terrain3D/releases/download/v1.1.0-stable/Terrain3D_v1.1.0-stable.zip" terrain terrain_3d
fetch "https://github.com/effekseer/EffekseerForGodot4/releases/download/1.80.7/EffekseerForGodot4-180_7.zip" effekseer effekseer
fetch "https://github.com/Zylann/godot_voxel/releases/download/v1.7x/GodotVoxelExtension.zip" voxel zylann.voxel

git clone -q --depth 1 https://github.com/effekseer/EffekseerForGodot4 "$TMP/efk-repo"
rm -rf "$EFFECTS"
mkdir -p "$EFFECTS"
cp -R "$TMP/efk-repo/Demo/effects/effect-materials" "$EFFECTS/effect-materials"
find "$EFFECTS" -name '*.import' -delete
# the .fbx files are editor sources; the effects load the .efkmodel files
find "$EFFECTS" -iname '*.fbx' -delete
cp "$TMP/efk-repo/LICENSE" "$EFFECTS/LICENSE-Effekseer.txt" 2>/dev/null || true
test -s "$EFFECTS/effect-materials/ef_fire02.efkefc"
echo "Add-ons ready: $(ls "$ADDONS" | tr '\n' ' ')"
