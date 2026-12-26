#!/bin/bash
set -e
ROOT="$(cd "$(dirname "$0")" && pwd)"

V=$(ls /root/.local/share/godot/export_templates)
mkdir -p ~/.local/share/godot/export_templates ~/.config
mv /root/.config/godot ~/.config/godot
mv /root/.local/share/godot/export_templates/$V ~/.local/share/godot/export_templates/$V

mkdir -p /tmp/w
cd /tmp/w
urls=$(wget -qO- --header="Authorization: Bearer $TOKEN" https://api.github.com/repos/godotengine/webrtc-native/releases/latest | grep -o 'https://[^"]*\.zip')
for u in $urls; do wget -q "$u"; done
for z in *.zip; do unzip -qo "$z"; done
f=$(find /tmp/w -name '*.gdextension' | head -n1)
[ -n "$f" ] || { echo "gdextension bulunamadi"; exit 1; }
cp -r "$(dirname "$f")" "$ROOT/webrtc"

# release APK ("hata ayiklama" uyarisi cikmasin)
export GODOT_ANDROID_KEYSTORE_RELEASE_PATH=$(find /root -name debug.keystore | head -n1)
export GODOT_ANDROID_KEYSTORE_RELEASE_USER=androiddebugkey
export GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD=android
cd "$ROOT"
godot --headless --import || true
godot --headless --export-release Android build.apk
test -f build.apk
