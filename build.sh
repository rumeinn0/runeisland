#!/bin/bash
# RuneIsland — derler, build/RuneIsland.app paketini oluşturur ve /Applications'a kurar.
#   ./build.sh            → derle + /Applications'a kur
#   ./build.sh --no-install → sadece derle
set -euo pipefail
cd "$(dirname "$0")"

APP_NAME="RuneIsland"
# .noindex: Spotlight bu klasörü taramaz, böylece aramada iki kopya görünmez.
BUNDLE="build/app.noindex/${APP_NAME}.app"
INSTALL_DIR="/Applications"

# SwiftUI makroları (@State) tam Xcode gerektirir; varsa onu kullan.
if [ -z "${DEVELOPER_DIR:-}" ] && [ -d /Applications/Xcode.app ]; then
  export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
fi

echo "▸ Derleniyor…"
swift build -c release
BIN_DIR=$(swift build -c release --show-bin-path)

echo "▸ Uygulama paketi hazırlanıyor…"
rm -rf "$BUNDLE" "build/${APP_NAME}.app"
mkdir -p build/app.noindex "$BUNDLE/Contents/MacOS" "$BUNDLE/Contents/Resources"
cp "$BIN_DIR/NewRuneIsland" "$BUNDLE/Contents/MacOS/RuneIsland"
cp Resources/Info.plist "$BUNDLE/Contents/Info.plist"
if command -v git >/dev/null 2>&1 && git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  BASE_VER=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$BUNDLE/Contents/Info.plist")
  MAJOR_MINOR=$(echo "$BASE_VER" | awk -F. '{print $1 "." ($2 == "" ? "0" : $2)}')
  COMMIT_NUM=$(git rev-list --count HEAD)
  /usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString ${MAJOR_MINOR}.${COMMIT_NUM}" "$BUNDLE/Contents/Info.plist"
  /usr/libexec/PlistBuddy -c "Set :CFBundleVersion ${COMMIT_NUM}" "$BUNDLE/Contents/Info.plist"
fi

# Simge: Resources/AppIcon-1024.png (Scripts/icon_designs.swift ile çizildi, "Gümüş") tüm boyutlara küçültülür.
if [ -f Resources/AppIcon-1024.png ] && { [ ! -f build/AppIcon.icns ] || [ Resources/AppIcon-1024.png -nt build/AppIcon.icns ]; }; then
  echo "▸ Simge hazırlanıyor…"
  rm -rf build/AppIcon.iconset && mkdir -p build/AppIcon.iconset
  for sz in 16 32 128 256 512; do
    sips -z $sz $sz Resources/AppIcon-1024.png --out build/AppIcon.iconset/icon_${sz}x${sz}.png >/dev/null
    d=$((sz * 2))
    sips -z $d $d Resources/AppIcon-1024.png --out build/AppIcon.iconset/icon_${sz}x${sz}@2x.png >/dev/null
  done
  iconutil -c icns build/AppIcon.iconset -o build/AppIcon.icns
elif [ ! -f build/AppIcon.icns ]; then
  echo "▸ Simge çiziliyor…"
  rm -rf build/AppIcon.iconset
  swift Scripts/make_icon.swift build/AppIcon.iconset
  iconutil -c icns build/AppIcon.iconset -o build/AppIcon.icns
fi
cp build/AppIcon.icns "$BUNDLE/Contents/Resources/AppIcon.icns"

# Sabit bir geliştirici sertifikasıyla imzala: macOS izinleri (Erişilebilirlik, Otomasyon…)
# her yeniden derlemede sıfırlanmaz. Sertifika yoksa geçici (ad-hoc) imza kullanılır.
SIGN_LINE=$(security find-identity -v -p codesigning 2>/dev/null | grep -E 'Developer ID Application|Apple Development' | head -n 1 || true)
SIGN_ID=$(echo "$SIGN_LINE" | awk '{print $2}')
SIGN_ARGS=(--force --deep --sign "$SIGN_ID")
if echo "$SIGN_LINE" | grep -q "Developer ID Application"; then
  SIGN_ARGS+=(--options runtime --timestamp)
fi
if [ -n "$SIGN_ID" ] && codesign "${SIGN_ARGS[@]}" "$BUNDLE" >/dev/null 2>&1; then
  echo "▸ İmzalandı (kalıcı izinler)"
else
  codesign --force --deep --sign - "$BUNDLE" >/dev/null 2>&1 || true
fi
echo "✅ Paket hazır: $BUNDLE"

if [ "${1:-}" != "--no-install" ]; then
  echo "▸ $INSTALL_DIR klasörüne kuruluyor…"
  pkill -x RuneIsland 2>/dev/null || true
  pkill -x NewRuneIsland 2>/dev/null || true
  rm -rf "$INSTALL_DIR/${APP_NAME}.app" "$INSTALL_DIR/NewRune Island.app"
  cp -R "$BUNDLE" "$INSTALL_DIR/"
  # Launchpad ve Spotlight'ın uygulamayı hemen görmesi için kaydet.
  LSREG=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister
  "$LSREG" -u "$PWD/build/${APP_NAME}.app" >/dev/null 2>&1 || true
  "$LSREG" -u "$PWD/$BUNDLE" >/dev/null 2>&1 || true
  "$LSREG" -f "$INSTALL_DIR/${APP_NAME}.app" >/dev/null 2>&1 || true
  echo "✅ Kuruldu: $INSTALL_DIR/${APP_NAME}.app"
  echo "   Açmak için: open \"$INSTALL_DIR/${APP_NAME}.app\""
fi
