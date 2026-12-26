#!/usr/bin/env bash
set -Eeuo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT
LOG=/tmp/export.log
touch "$LOG"
fail() { echo "::error::$1%0A$(grep -vE 'fontconfig|get_system_font|^\[' "$LOG" | tail -n 25 | sed ':a;N;$!ba;s/\n/%0A/g')"; exit 1; }

apt-get update -qq && apt-get install -y -qq libfontconfig1 >/dev/null || true
adb start-server >/dev/null 2>&1 || true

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
[ -n "$URL" ] || fail "WebRTC paketi bulunamadi"
wget -qO "$TMP_DIR/webrtc.zip" "$URL"
unzip -q "$TMP_DIR/webrtc.zip" -d "$TMP_DIR/w"
[ -d "$TMP_DIR/w/addons/webrtc_native" ] || fail "paket yapisi beklenenden farkli"
cp -a "$TMP_DIR/w/addons" "$ROOT/"

echo "==> Import"
# Godot 4.5 import sonunda cokebiliyor; APK asagida ayrica dogrulaniyor
godot --headless --path "$ROOT" --import || echo "::warning::import coktu, devam ediliyor"
mkdir -p "$ROOT/.godot"
echo "res://addons/webrtc_native/webrtc_native.gdextension" > "$ROOT/.godot/extension_list.cfg"

echo "==> APK (release)"
export GODOT_ANDROID_KEYSTORE_RELEASE_PATH=/root/debug.keystore
export GODOT_ANDROID_KEYSTORE_RELEASE_USER=androiddebugkey
export GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD=android
godot --headless --path "$ROOT" --export-release Android "$ROOT/build.apk" 2>&1 | tee "$LOG" || echo "::warning::godot hata koduyla cikti"
[ -s "$ROOT/build.apk" ] && unzip -tq "$ROOT/build.apk" || fail "APK olusmadi"
unzip -l "$ROOT/build.apk" | grep 'libwebrtc_native' || fail "WebRTC APK icinde yok"
