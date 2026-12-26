#!/usr/bin/env bash
set -Eeuo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT

echo "==> Godot sablonlari"
VER="$(ls /root/.local/share/godot/export_templates | head -n1)"
mkdir -p "$HOME/.config" "$HOME/.local/share/godot/export_templates"
if [ ! -d "$HOME/.config/godot" ]; then cp -a /root/.config/godot "$HOME/.config/godot"; fi
if [ ! -d "$HOME/.local/share/godot/export_templates/$VER" ]; then
  cp -a "/root/.local/share/godot/export_templates/$VER" "$HOME/.local/share/godot/export_templates/"
fi

echo "==> WebRTC eklentisi"
API="https://api.github.com/repos/godotengine/webrtc-native/releases/latest"
JSON="$(wget -qO- --header="Authorization: Bearer ${TOKEN:-}" "$API")"
URL="$(printf '%s\n' "$JSON" | grep -oE 'https://[^"]*/godot-extension-webrtc_native\.zip"' | head -n1 | tr -d '"')"
[ -n "$URL" ] || { echo "HATA: WebRTC paketi bulunamadi"; exit 1; }
wget -qO "$TMP_DIR/webrtc.zip" "$URL"
unzip -q "$TMP_DIR/webrtc.zip" -d "$TMP_DIR/w"
[ -d "$TMP_DIR/w/addons/webrtc_native" ] || { echo "HATA: paket yapisi beklenenden farkli"; exit 1; }
cp -a "$TMP_DIR/w/addons" "$ROOT/"

echo "==> Import"
godot --headless --path "$ROOT" --import

echo "==> APK (release)"
export GODOT_ANDROID_KEYSTORE_RELEASE_PATH=/root/debug.keystore
export GODOT_ANDROID_KEYSTORE_RELEASE_USER=androiddebugkey
export GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD=android
godot --headless --path "$ROOT" --export-release Android "$ROOT/build.apk"
[ -s "$ROOT/build.apk" ] || { echo "HATA: APK olusmadi"; exit 1; }

echo "==> WebRTC APK icinde mi?"
unzip -l "$ROOT/build.apk" | grep 'libwebrtc_native' || { echo "HATA: WebRTC kutuphanesi APK icinde yok"; exit 1; }
