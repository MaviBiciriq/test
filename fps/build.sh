#!/bin/bash
set -e
ROOT="$(cd "$(dirname "$0")" && pwd)"

# Godot sablonlari
mkdir -p ~/.local/share/godot/export_templates ~/.config
mv /root/.config/godot ~/.config/godot
mv /root/.local/share/godot/export_templates/4.3.stable ~/.local/share/godot/export_templates/4.3.stable

# WebRTC eklentisi (wget: imajda curl yok)
mkdir -p /tmp/w
cd /tmp/w
urls=$(wget -qO- --header="Authorization: Bearer $TOKEN" https://api.github.com/repos/godotengine/webrtc-native/releases/latest | grep -o 'https://[^"]*\.zip')
for u in $urls; do
  echo "Indiriliyor: $u"
  wget -q "$u"
done
for z in *.zip; do unzip -qo "$z"; done
f=$(find /tmp/w -name '*.gdextension' | head -n1)
[ -n "$f" ] || { echo "gdextension bulunamadi"; exit 1; }
cp -r "$(dirname "$f")" "$ROOT/webrtc"

# APK
cd "$ROOT"
godot --headless --import || true
godot --headless --export-debug Android build.apk
test -f build.apk
