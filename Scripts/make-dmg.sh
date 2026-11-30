#!/bin/bash
# RuneIsland — paylaşmak için sürükle-bırak kurulumlu DMG oluşturur.
#   ./Scripts/make-dmg.sh   → build/RuneIsland-<sürüm>.dmg
set -euo pipefail
cd "$(dirname "$0")/.."

./build.sh --no-install

APP="build/app.noindex/RuneIsland.app"
VERSION=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" Resources/Info.plist)
DMG="build/RuneIsland-${VERSION}.dmg"
STAGE="build/dmg.noindex"

echo "▸ DMG hazırlanıyor…"
rm -rf "$STAGE" "$DMG"
mkdir -p "$STAGE"
cp -R "$APP" "$STAGE/"
ln -s /Applications "$STAGE/Uygulamalar"
cat > "$STAGE/Nasıl açılır.txt" <<'TXT'
RuneIsland nasıl kurulur

1. RuneIsland'ı yandaki "Uygulamalar" klasörüne sürükle.
2. Uygulamalar klasöründen RuneIsland'ı aç.
3. macOS "geliştirici doğrulanamadı" derse:
   Sistem Ayarları › Gizlilik ve Güvenlik › en altta "Yine de Aç" düğmesine bas.
4. İlk açılışta ayarlar penceresi gelir. Bildirimler için Erişilebilirlik,
   Rahatsız Etme için Tam Disk Erişimi iznini oradan verebilirsin.

Gereken: macOS 14 veya üstü.
TXT

hdiutil create -volname "RuneIsland ${VERSION}" -srcfolder "$STAGE" -fs HFS+ -format UDZO -ov "$DMG" >/dev/null
rm -rf "$STAGE"
echo "✅ Hazır: $DMG ($(du -h "$DMG" | cut -f1))"
