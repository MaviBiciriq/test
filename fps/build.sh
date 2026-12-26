#!/usr/bin/env bash
set -Eeuo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
GODOT_VERSION="4.3.stable"
GODOT_HOME="${HOME:-/root}"
TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT

echo "==> Preparing Godot export templates"
mkdir -p "$GODOT_HOME/.config" "$GODOT_HOME/.local/share/godot/export_templates"

if [ -d /root/.config/godot ] && [ ! -d "$GODOT_HOME/.config/godot" ]; then
  cp -a /root/.config/godot "$GODOT_HOME/.config/godot"
fi

TEMPLATE_SOURCE="/root/.local/share/godot/export_templates/$GODOT_VERSION"
TEMPLATE_TARGET="$GODOT_HOME/.local/share/godot/export_templates/$GODOT_VERSION"
if [ -d "$TEMPLATE_SOURCE" ] && [ ! -d "$TEMPLATE_TARGET" ]; then
  cp -a "$TEMPLATE_SOURCE" "$TEMPLATE_TARGET"
fi

if [ ! -d "$TEMPLATE_TARGET" ]; then
  echo "ERROR: Godot $GODOT_VERSION export templates were not found." >&2
  exit 1
fi

echo "==> Downloading the Godot 4 WebRTC GDExtension"
API_URL="https://api.github.com/repos/godotengine/webrtc-native/releases/latest"
RELEASE_JSON="$(wget -qO- --header='Accept: application/vnd.github+json' "$API_URL")"

# Read only the matching asset field. Grepping every URL in release metadata
# can accidentally capture Markdown links with a trailing ')' character.
ASSET_URL="$(
  printf '%s\n' "$RELEASE_JSON" |
    grep -oE '"browser_download_url"[[:space:]]*:[[:space:]]*"[^"]*godot-extension-webrtc_native\.zip"' |
    sed -E 's/^"browser_download_url"[[:space:]]*:[[:space:]]*"([^"]+)"$/\1/' |
    head -n 1
)"

if [ -z "$ASSET_URL" ]; then
  echo "ERROR: Could not find godot-extension-webrtc_native.zip in the latest release." >&2
  exit 1
fi

wget -qO "$TMP_DIR/webrtc.zip" "$ASSET_URL"
mkdir -p "$TMP_DIR/webrtc"
unzip -q "$TMP_DIR/webrtc.zip" -d "$TMP_DIR/webrtc"

GDEXTENSION_FILE="$(find "$TMP_DIR/webrtc" -type f -name '*.gdextension' -print -quit)"
if [ -z "$GDEXTENSION_FILE" ]; then
  echo "ERROR: The WebRTC archive does not contain a .gdextension file." >&2
  exit 1
fi

mkdir -p "$ROOT/webrtc"
cp -a "$(dirname "$GDEXTENSION_FILE")/." "$ROOT/webrtc/"

echo "==> Importing Godot project"
cd "$ROOT"
godot --headless --path "$ROOT" --editor --import

echo "==> Exporting Android APK"
godot --headless --path "$ROOT" --export-debug Android "$ROOT/build.apk"

if [ ! -s "$ROOT/build.apk" ]; then
  echo "ERROR: APK export did not produce a non-empty build.apk." >&2
  exit 1
fi

echo "==> APK created: $ROOT/build.apk"
