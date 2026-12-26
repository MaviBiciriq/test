#!/usr/bin/env bash
set -Eeuo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TMP_DIR="$(mktemp -d)"
LOG="${RUNNER_TEMP:-/tmp}/godot-export.log"
APK="$ROOT/build.apk"
GODOT_BIN="${GODOT_BIN:-godot}"

cleanup() {
  rm -rf "$TMP_DIR"
}
trap cleanup EXIT

: > "$LOG"

fail() {
  local message="$1"
  echo "::error::$message"
  if [ -s "$LOG" ]; then
    echo "---- Godot output (last 50 lines) ----"
    tail -n 50 "$LOG"
  fi
  exit 1
}

command -v "$GODOT_BIN" >/dev/null 2>&1 || fail "Godot executable bulunamadi: $GODOT_BIN"
for tool in wget unzip sha256sum find sort; do
  command -v "$tool" >/dev/null 2>&1 || fail "Gerekli komut bulunamadi: $tool"
done

echo "==> Sistem kutuphaneleri"
if ! ldconfig -p 2>/dev/null | grep -q 'libfontconfig\.so\.1'; then
  command -v apt-get >/dev/null 2>&1 || fail "libfontconfig eksik ve apt-get bulunamadi"
  apt-get update -qq || fail "Paket listesi guncellenemedi"
  apt-get install -y -qq libfontconfig1 || fail "libfontconfig1 kurulamadi"
fi

if command -v adb >/dev/null 2>&1; then
  adb start-server >/dev/null 2>&1 || echo "::warning::ADB server baslatilamadi; export yine denenecek"
fi

echo "==> Godot surumu"
GODOT_VERSION="$("$GODOT_BIN" --version 2>&1)" || fail "Godot surumu okunamadi"
echo "$GODOT_VERSION"

echo "==> Android export template kontrolu"
TEMPLATE_SOURCE="${GODOT_TEMPLATE_SOURCE:-/root/.local/share/godot/export_templates}"
[ -d "$TEMPLATE_SOURCE" ] || fail "Export template klasoru bulunamadi: $TEMPLATE_SOURCE"

VER="$(find "$TEMPLATE_SOURCE" -mindepth 1 -maxdepth 1 -type d -printf '%f\n' | sort -V | tail -n 1)"
[ -n "$VER" ] || fail "Export template surumu bulunamadi"

mkdir -p "$HOME/.config" "$HOME/.local/share/godot/export_templates"
if [ -d /root/.config/godot ] && [ ! -d "$HOME/.config/godot" ]; then
  cp -a /root/.config/godot "$HOME/.config/godot"
fi
if [ "$TEMPLATE_SOURCE/$VER" != "$HOME/.local/share/godot/export_templates/$VER" ] &&
   [ ! -d "$HOME/.local/share/godot/export_templates/$VER" ]; then
  cp -a "$TEMPLATE_SOURCE/$VER" "$HOME/.local/share/godot/export_templates/"
fi

echo "==> WebRTC eklentisi (sabit surum)"
WEBRTC_VERSION="1.2.2-stable"
WEBRTC_SHA256="98e9446921740d995bd9ca1be48798dc3c2ceed51e044a25ce18b3cff11f56e5"
WEBRTC_URL="https://github.com/godotengine/webrtc-native/releases/download/$WEBRTC_VERSION/godot-extension-webrtc_native.zip"

wget --https-only --max-redirect=10 -qO "$TMP_DIR/webrtc.zip" "$WEBRTC_URL" ||
  fail "WebRTC eklentisi indirilemedi"
echo "$WEBRTC_SHA256  $TMP_DIR/webrtc.zip" | sha256sum -c - ||
  fail "WebRTC eklentisinin SHA-256 dogrulamasi basarisiz"

unzip -q "$TMP_DIR/webrtc.zip" -d "$TMP_DIR/webrtc" ||
  fail "WebRTC arsivi acilamadi"
[ -f "$TMP_DIR/webrtc/addons/webrtc_native/webrtc_native.gdextension" ] ||
  fail "WebRTC eklentisi beklenen dosya yapisinda degil"

mkdir -p "$ROOT/addons"
rm -rf "$ROOT/addons/webrtc_native"
cp -a "$TMP_DIR/webrtc/addons/webrtc_native" "$ROOT/addons/"

EXTENSION_FILE="$ROOT/addons/webrtc_native/webrtc_native.gdextension"
ANDROID_RELEASE_LIBRARY="$ROOT/addons/webrtc_native/lib/libwebrtc_native.android.template_release.arm64.so"

[ -f "$EXTENSION_FILE" ] || fail "WebRTC GDExtension dosyasi bulunamadi"
[ -f "$ANDROID_RELEASE_LIBRARY" ] || fail "WebRTC Android ARM64 Release kutuphanesi eklenti arsivinde yok"
grep -Fq 'android.release.arm64 = "lib/libwebrtc_native.android.template_release.arm64.so"' "$EXTENSION_FILE" ||
  fail "WebRTC GDExtension ayarinda Android ARM64 Release kutuphanesi tanimli degil"

echo "==> Godot import"
# Godot 4.5 headless import, bazi CI container'larinda tarama sonrasinda
# upstream crash verebiliyor. APK export temiz bir ciktiyla ayrica dogrulaniyor.
if ! "$GODOT_BIN" --headless --path "$ROOT" --import 2>&1 | tee "$LOG"; then
  echo "::warning::Godot import komutu hata koduyla bitti; APK export dogrulamasi devam edecek"
fi

echo "==> GDExtension kaydini sabitle"
mkdir -p "$ROOT/.godot"
cat > "$ROOT/.godot/extension_list.cfg" <<'EXTENSION_LIST'
res://addons/webrtc_native/webrtc_native.gdextension
EXTENSION_LIST
grep -Fxq "res://addons/webrtc_native/webrtc_native.gdextension" "$ROOT/.godot/extension_list.cfg" ||
  fail "WebRTC GDExtension kaydi olusturulamadi"

echo "==> Android APK export"
export GODOT_ANDROID_KEYSTORE_RELEASE_PATH="${GODOT_ANDROID_KEYSTORE_RELEASE_PATH:-/root/debug.keystore}"
export GODOT_ANDROID_KEYSTORE_RELEASE_USER="${GODOT_ANDROID_KEYSTORE_RELEASE_USER:-androiddebugkey}"
export GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD="${GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD:-android}"

[ -f "$GODOT_ANDROID_KEYSTORE_RELEASE_PATH" ] ||
  fail "Android imzalama anahtari bulunamadi: $GODOT_ANDROID_KEYSTORE_RELEASE_PATH"

rm -f "$APK"
if ! "$GODOT_BIN" --headless --path "$ROOT" --export-release Android "$APK" 2>&1 | tee "$LOG"; then
  fail "Godot Android export islemi basarisiz"
fi

[ -s "$APK" ] || fail "APK olusmadi veya bos"
unzip -tq "$APK" || fail "APK arsiv dogrulamasi basarisiz"
APK_CONTENTS="$TMP_DIR/apk-contents.txt"
unzip -Z1 "$APK" > "$APK_CONTENTS" || fail "APK dosya listesi okunamadi"
if ! grep -Fq 'libwebrtc_native.android.template_release.arm64.so' "$APK_CONTENTS"; then
  echo "APK icindeki yerel kutuphaneler:"
  grep -E '\.so$' "$APK_CONTENTS" || true
  fail "WebRTC Android ARM64 Release kutuphanesi APK icinde bulunamadi"
fi

echo "==> APK hazir: $APK"
