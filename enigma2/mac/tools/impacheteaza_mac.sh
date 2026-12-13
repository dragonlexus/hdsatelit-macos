#!/bin/bash
# HD Satelit pentru macOS (MAC1312A): aduna „HD Satelit.app” si „HDSatelit-<versiune>-macOS-<arh>.dmg” din ce a facut
# construieste_mac.sh: enigma2 + libhdspath.dylib, toate bibliotecile Homebrew de care depinde (dylibbundler, in
# Contents/Frameworks), Python integrat (biblioteca standard + twisted etc.), pluginurile GStreamer, radacina imaginii,
# poza de pornire si fundalul ca pe receptoare. Semnare ad-hoc (fara cont Apple Developer; pe arm64 e obligatorie).
# .dmg cu un singur ecran: aplicatia si scurtatura spre Aplicatii (omul trage iconita).
# Folosire: mac/tools/impacheteaza_mac.sh <dosar iesire> [versiune]
set -uo pipefail
OUT=$(cd "${1:?iesire}" && pwd); VER=${2:-0.8.1}; SEED=${3:-}; [ -n "$SEED" ] && SEED=$(cd "$SEED" && pwd)
PY=${HDS_PYTHON:-python3.14}; PYV=$($PY -c 'import sys; print("%d.%d" % sys.version_info[:2])')
BREW=${HDS_PREFIX:-$(brew --prefix 2>/dev/null || echo /opt/local)}; ARH=$(uname -m)
B=$OUT/build
APP="$OUT/pachet/HD Satelit.app"; C="$APP/Contents"; R="$C/Resources"
rm -rf "$OUT/pachet"; mkdir -p "$C/MacOS" "$C/Frameworks" "$R/python/lib" "$R/lib"
echo "== $(date +%T) .app"
cp "$OUT/enigma2" "$C/MacOS/enigma2"; cp "$OUT/libhdspath.dylib" "$C/Frameworks/"
# radacina imaginii
cp -R "$OUT/root" "$R/radacina"
# datele de inceput (copiate in datele omului la prima pornire, ca pe Linux): canale de proba, setari, tuxbox; enigma.info; sigla PC
if [ -n "$SEED" ]; then
  mkdir -p "$R/radacina/usr/share/hdsatelit/seed/etc/enigma2" "$R/radacina/usr/share/hdsatelit/seed/etc/tuxbox"
  cp -R "$SEED/etc-enigma2/." "$R/radacina/usr/share/hdsatelit/seed/etc/enigma2/"; cp -R "$SEED/tuxbox/." "$R/radacina/usr/share/hdsatelit/seed/etc/tuxbox/"
  sed -i '' 's#primary_skin=.*#primary_skin=HDSatelit/skin.xml#' "$R/radacina/usr/share/hdsatelit/seed/etc/enigma2/settings"
  cp "$SEED/enigma.info" "$R/radacina/usr/lib/enigma.info" 2>/dev/null
  cp "$SEED"/poze/pornire-pc*.png "$R/radacina/usr/share/enigma2/" 2>/dev/null
fi
# poza de pornire (sigla HD Satelit pe grila receptoarelor) ca BMP 1280x720; fundalul fundal-pc.bmp vine din skin/usr
$PY -m pip install -q --break-system-packages --target "$OUT/pil" pillow >/dev/null 2>&1
PYTHONPATH="$OUT/pil" $PY - "$B/win/instalator/poze/pornire-windows.png" "$R/radacina/usr/share/enigma2/pornire.bmp" <<'EOF'
import sys
from PIL import Image
im = Image.open(sys.argv[1]).convert("RGB")
sc = max(1280 / im.width, 720 / im.height)
im = im.resize((round(im.width * sc), round(im.height * sc)), Image.LANCZOS)
x, y = (im.width - 1280) // 2, (im.height - 720) // 2
im.crop((x, y, x + 1280, y + 720)).save(sys.argv[2], "BMP")
EOF
# Python: biblioteca standard (fara teste) + pachetele de care are nevoie interfata
PYPRE=$($PY -c 'import sys; print(sys.base_prefix)')
mkdir -p "$R/python/lib/python$PYV"
(cd "$PYPRE/lib/python$PYV" && tar -c --exclude='test' --exclude='tests' --exclude='__pycache__' --exclude='idlelib' --exclude='tkinter' --exclude='turtledemo' --exclude='ensurepip' --exclude='site-packages' .) | (cd "$R/python/lib/python$PYV" && tar -x)
[ -d "$OUT/site" ] || $PY -m pip install -q --break-system-packages --target "$OUT/site" twisted pillow requests six pyopenssl cryptography service_identity
cp -RL "$OUT/site" "$R/python/site"
# GStreamer: pluginurile si GIO (TLS pentru HTTPS)
cp -RL "$BREW/lib/gstreamer-1.0" "$R/lib/" 2>"$OUT/gst-copiere.log"   # -L: in Homebrew pluginurile sunt legaturi spre Cellar (cele rupte se sar); rm -rf "$R/lib/gstreamer-1.0/include" "$R/lib/gstreamer-1.0/pkgconfig"
rm -f "$R"/lib/gstreamer-1.0/libgstpython*   # gst-python cere alt Python (al Homebrew), nu cel al programului
# pluginurile cu ferestre GTK/Qt (gtk3 si gtk4 in acelasi proces se bat la nivel Objective-C) nu trebuie: imaginea vine prin appsink
rm -f "$R"/lib/gstreamer-1.0/libgstgtk* "$R"/lib/gstreamer-1.0/libgstqml* "$R"/lib/gstreamer-1.0/libgstqt* "$R"/lib/gstreamer-1.0/libgstqt6*
# cititorul de pluginuri al GStreamer (proces separat), langa enigma2, ca @executable_path/../Frameworks sa fie acelasi
for sc in "$BREW"/libexec/gstreamer-1.0/gst-plugin-scanner "$BREW"/opt/gstreamer/libexec/gstreamer-1.0/gst-plugin-scanner; do [ -f "$sc" ] && { cp -L "$sc" "$C/MacOS/gst-plugin-scanner"; break; }; done
# python3 al pachetului (procesele Python separate ale interfetei) langa enigma2 (aceleasi @executable_path/../Frameworks);
# <PYTHONHOME>/bin/python3 il cheama (Components/HdsCulegereProces.interpretor), iar PATH il pune primul (shutil.which)
if [ -f "$OUT/python3" ]; then
  cp "$OUT/python3" "$C/MacOS/python3"; mkdir -p "$R/python/bin"
  printf '#!/bin/sh\nexec "$(cd "$(dirname "$0")/../../.." && pwd)/MacOS/python3" "$@"\n' > "$R/python/bin/python3"
  chmod +x "$R/python/bin/python3"; ln -sf python3 "$R/python/bin/python"
fi
# ionice nu exista pe macOS (HdsIndexCanale porneste „nice -n 19 ionice -c3 python3 ...”: fara el, cod 127): acelasi rost,
# fara prioritatea de disc (macOS n-are clase ionice); optiunile se sar, comanda ramasa ruleaza
mkdir -p "$R/python/bin"
printf '#!/bin/sh\nwhile [ $# -gt 0 ]; do case "$1" in -c|-n|-p|-P|-u) shift 2;; -c*|-n*|-p*|-P*|-u*|-t) shift;; --) shift; break;; *) break;; esac; done\n[ $# -gt 0 ] && exec "$@"\n' > "$R/python/bin/ionice"
chmod +x "$R/python/bin/ionice"
mkdir -p "$R/lib/gio/modules"; cp "$BREW"/lib/gio/modules/libgio*.so "$R/lib/gio/modules/" 2>/dev/null
# lansatorul: variabilele ca pe Windows (hdsatelit.c), datele omului in ~/Library/Application Support/HD Satelit
cat > "$C/MacOS/HDSatelit" <<'EOF'
#!/bin/bash
C="$(cd "$(dirname "$0")/.." && pwd)"; R="$C/Resources"
DATA="$HOME/Library/Application Support/HD Satelit"
mkdir -p "$DATA/root/etc/enigma2" "$DATA/root/home/root/logs" "$DATA/root/media/hdd/movie" "$DATA/root/var/lib/opkg/info" "$DATA/root/sys/class/net" "$DATA/root/proc/bus" "$DATA/root/tmp" "$DATA/root/var/run" "$DATA/root/run"
[ -f "$DATA/root/etc/enigma2/settings" ] || cp -R -n "$R/radacina/usr/share/hdsatelit/seed/etc/." "$DATA/root/etc/" 2>/dev/null
export HDS_APP="$R/radacina" HDS_DATA="$DATA" HDS_PC=1 HDS_PROGRAM=macos HDS_RADACINA="$DATA/root"
export ENIGMA_SDL_TITLE="${ENIGMA_SDL_TITLE:-HD Satelit macOS}" LANG="${LANG:-en_US.UTF-8}"
export prefix=/usr sysconfdir=/etc localstatedir=/var
PYV=$(ls "$R/python/lib" | head -1)
export PYTHONHOME="$R/python" PYTHONPATH="$R/radacina/usr/lib/enigma2/python:$R/python/site" PYTHONUNBUFFERED=1 PYTHONPYCACHEPREFIX="$DATA/pyc"
export GST_PLUGIN_SYSTEM_PATH="$R/lib/gstreamer-1.0" GST_PLUGIN_PATH="" GST_REGISTRY="$DATA/gst-registry-$(uname -m).bin" GST_PLUGIN_SCANNER="$C/MacOS/gst-plugin-scanner"
export PATH="$R/python/bin:$PATH"
export GIO_MODULE_DIR="$R/lib/gio/modules" SSL_CERT_FILE="$R/python/site/certifi/cacert.pem"
export HDS_PORNIRE_BMP=/usr/share/enigma2/pornire.bmp
# sdl2-compat (SDL2 din Homebrew) incarca SDL3 dupa nume (dlopen "libSDL3.0.dylib"): il cauta si in Frameworks
export DYLD_FALLBACK_LIBRARY_PATH="$C/Frameworks:/usr/local/lib:/usr/lib"
# libhdspath e legata de enigma2 si interpunerea ei merge asa (proba_hdspath, DYLD_PRINT_INTERPOSING). NU se insereaza cu
# DYLD_INSERT_LIBRARIES: programele sistemului (arm64e) pornite de enigma2 ar cadea la incarcarea unei biblioteci arm64.
L="$DATA/root/home/root/logs/enigma2-consola.log"; [ -f "$L" ] && [ $(stat -f %z "$L") -gt 20000000 ] && mv -f "$L" "$L.1"
# HDSatelit --comanda <program> [argumente]: ruleaza programul cu mediul aplicatiei (depanare: python3 al pachetului, ajutoarele)
if [ "${1:-}" = "--comanda" ]; then shift; exec "$@"; fi
exec "$C/MacOS/enigma2" >> "$L" 2>&1
EOF
chmod +x "$C/MacOS/HDSatelit"
# bibliotecile: enigma2, modulele Python compilate si pluginurile GStreamer -> Contents/Frameworks
echo "== $(date +%T) biblioteci"
# Homebrew: sdl2 e sdl2-compat (API-ul SDL2 peste SDL3), care incarca SDL3 la pornire (dlopen) din dosarul lui: SDL3 langa el
# sdl2-compat cauta intai „@loader_path/libSDL3.dylib” (libsdl-org/sdl2-compat, src/sdl2_compat.c): exact acest nume
for s3 in "$BREW"/lib/libSDL3.dylib "$BREW"/opt/sdl3/lib/libSDL3.dylib; do [ -f "$s3" ] && { cp -L "$s3" "$C/Frameworks/libSDL3.dylib"; break; }; done
S3=(); for f in "$C"/Frameworks/libSDL3*.dylib; do [ -f "$f" ] && S3+=("$f"); done
SC=(); [ -f "$C/MacOS/gst-plugin-scanner" ] && SC=("$C/MacOS/gst-plugin-scanner"); [ -f "$C/MacOS/python3" ] && SC+=("$C/MacOS/python3")
python3 "$B/mac/tools/aduna_biblioteci.py" "$C" "$BREW" "$C/MacOS/enigma2" "${SC[@]}" "${S3[@]}" "$C/Frameworks/libhdspath.dylib" "$R/python" "$R/lib" 2>&1 | tee "$OUT/biblioteci.log" | tail -15
# Info.plist si iconita
mkdir -p "$OUT/icon.iconset"
sips -s format png "$B/win/launcher/hdsatelit.ico" --out "$OUT/icon.png" >/dev/null 2>&1 || cp "$B/win/instalator/poze/pornire-windows.png" "$OUT/icon.png"
for s in 16 32 64 128 256 512; do sips -z $s $s "$OUT/icon.png" --out "$OUT/icon.iconset/icon_${s}x${s}.png" >/dev/null; done
iconutil -c icns "$OUT/icon.iconset" -o "$R/hdsatelit.icns" 2>/dev/null
cat > "$C/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleName</key><string>HD Satelit</string>
<key>CFBundleDisplayName</key><string>HD Satelit</string>
<key>CFBundleIdentifier</key><string>com.moneasoftware.hdsatelit</string>
<key>CFBundleVersion</key><string>$VER</string>
<key>CFBundleShortVersionString</key><string>$VER</string>
<key>CFBundleExecutable</key><string>HDSatelit</string>
<key>CFBundleIconFile</key><string>hdsatelit</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>LSMinimumSystemVersion</key><string>$(sw_vers -productVersion | cut -d. -f1).0</string>
<key>NSHighResolutionCapable</key><true/>
<key>NSLocalNetworkUsageDescription</key><string>HD Satelit foloseste tunerele receptorului din reteaua ta.</string>
</dict></plist>
EOF
# semnare ad-hoc: intai bibliotecile, apoi aplicatia
echo "== $(date +%T) semnare ad-hoc"
find "$C" -type f \( -name '*.dylib' -o -name '*.so' -o -path '*/Frameworks/*' \) -print0 | xargs -0 -n 50 codesign --force -s - 2>>"$OUT/codesign.log"
for x in "$C"/MacOS/enigma2 "$C"/MacOS/python3 "$C"/MacOS/gst-plugin-scanner; do [ -f "$x" ] && codesign --force -s - "$x" 2>>"$OUT/codesign.log"; done
codesign --force -s - "$APP" 2>>"$OUT/codesign.log"
codesign --verify --verbose=2 "$APP" >> "$OUT/codesign.log" 2>&1; tail -3 "$OUT/codesign.log"
# dependentele ramase spre Homebrew (trebuie 0)
# legaturile ramase spre afara pachetului, in TOATE fisierele Mach-O (trebuie 0) si versiunea minima de macOS ceruta
find "$C" -type f | while read -r f; do file -b "$f" | grep -q Mach-O || continue; id=$(otool -D "$f" | tail -n +2); otool -L "$f" | tail -n +2 | sed -E 's/^[[:space:]]+//; s/ \(compatibility.*$//' | grep -vxF "$id" | grep -vE '^(/usr/lib/|/System/|@executable_path/|@loader_path/|@rpath/)' | sed "s#^#$(basename "$f"): #"; done > "$OUT/legaturi-afara.txt"
echo "legaturi spre afara pachetului: $(wc -l < "$OUT/legaturi-afara.txt")"; head -10 "$OUT/legaturi-afara.txt"
find "$C" -type f \( -name '*.dylib' -o -name '*.so' -o -path '*/MacOS/enigma2' -o -path '*/Frameworks/*' \) -exec sh -c 'otool -l "$1" | awk "/minos/{print \$2; exit}"' _ {} \; | sort -V | uniq -c > "$OUT/minos.txt"
echo "versiunea minima de macOS ceruta de biblioteci:"; cat "$OUT/minos.txt"
# .dmg: un singur ecran (aplicatia + Aplicatii)
echo "== $(date +%T) .dmg"
D="$OUT/HDSatelit-$VER-macOS-$ARH.dmg"; rm -f "$D"
mkdir -p "$OUT/dmg"; rm -rf "$OUT/dmg/"*; cp -R "$APP" "$OUT/dmg/"; ln -s /Applications "$OUT/dmg/Aplicatii"
# hdiutil da uneori „Resource busy” imediat dupa copiere (indexarea Spotlight): se reincearca
for i in 1 2 3 4 5; do hdiutil create -volname "HD Satelit" -srcfolder "$OUT/dmg" -ov -format UDZO "$D" > "$OUT/hdiutil.log" 2>&1 && break; tail -1 "$OUT/hdiutil.log"; sleep 10; done
ls -l "$D"; shasum -a 256 "$D" | tee "$OUT/dmg-sha256.txt"
du -sh "$APP"
