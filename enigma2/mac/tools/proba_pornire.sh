#!/bin/bash
# HD Satelit pentru macOS (MAC1312A): porneste programul construit de construieste_mac.sh (fara pachet .app) si face capturi
# de ecran dupa cateva momente. Pe masina macOS a GitHub Actions exista o sesiune grafica, deci fereastra SDL se vede.
# Folosire: mac/tools/proba_pornire.sh <dosar iesire construieste_mac.sh> <secunde> [taste...]
set -uo pipefail
OUT=$(cd "${1:?iesire}" && pwd); SEC=${2:-60}
PY=${HDS_PYTHON:-python3.14}
SEED=${HDS_SEED:-}
DATA=$OUT/date-proba; rm -rf "$DATA"; mkdir -p "$DATA/root/etc/enigma2" "$DATA/root/home/root/logs" "$DATA/root/media/hdd" "$DATA/root/sys/class/net" "$DATA/root/proc/bus" "$DATA/root/var/run" "$DATA/root/run" "$OUT/capturi"
if [ -n "$SEED" ]; then cp -R "$SEED/etc-enigma2/." "$DATA/root/etc/enigma2/"; mkdir -p "$DATA/root/etc/tuxbox"; cp -R "$SEED/tuxbox/." "$DATA/root/etc/tuxbox/"; sed -i '' 's#primary_skin=.*#primary_skin=HDSatelit/skin.xml#' "$DATA/root/etc/enigma2/settings"; fi
[ -d "$OUT/site" ] || $PY -m pip install -q --break-system-packages --target "$OUT/site" twisted pillow requests six pyopenssl cryptography service_identity 2>&1 | tail -3
export HDS_APP="$OUT/root" HDS_DATA="$DATA" HDS_PC=1 HDS_PROGRAM=macos ENIGMA_SDL_TITLE="HD Satelit macOS" HDS_RADACINA="$DATA/root"
export prefix=/usr sysconfdir=/etc localstatedir=/var
export PYTHONPATH="$OUT/root/usr/lib/enigma2/python:$OUT/site" PYTHONUNBUFFERED=1 PYTHONPYCACHEPREFIX="$DATA/pyc"
export HDS_PORNIRE_BMP=/usr/share/enigma2/pornire.bmp
export ENIGMA_DEBUG_LVL=4
B_=${HDS_PREFIX:-$(brew --prefix 2>/dev/null)}; export DYLD_FALLBACK_LIBRARY_PATH="$B_/lib:/usr/local/lib:/usr/lib"
PF=$OUT/root/usr/share/enigma2; [ -f "$PF/pornire.bmp" ] || cp "$OUT/build/win/instalator/poze/pornire-windows.png" "$PF/pornire-proba.png" 2>/dev/null
mkdir -p "$DATA/root/etc/enigma2"; printf 'config.misc.firstrun=false\nconfig.misc.languageselected=true\nconfig.misc.videowizardenabled=false\nconfig.hdsatelit.cautaSetariAnuntat=true\n' >> "$DATA/root/etc/enigma2/settings"
[ -n "${HDS_SETARI:-}" ] && cp "$HDS_SETARI" "$DATA/root/etc/enigma2/settings"
cd "$OUT"
# proba caii fara enigma2: interpunerea dyld muta caile? (libhdspath.dylib)
cc -o "$OUT/proba_hdspath" "$OUT/build/mac/tools/proba_hdspath.c" -L"$OUT" -lhdspath -Wl,-rpath,"$OUT" 2>&1 | tail -3
DYLD_PRINT_INTERPOSING=1 "$OUT/proba_hdspath" /usr/share/enigma2/skin_default/pal.png /usr/share/enigma2/HDSatelit/skin.xml /etc/enigma2 /usr/lib/enigma2/python/mytest.py 2> "$OUT/interpunere.log"
echo "proba_hdspath (biblioteca legata): cod $?"; grep -ci "interpos" "$OUT/interpunere.log" | xargs echo "randuri DYLD_PRINT_INTERPOSING:"; head -5 "$OUT/interpunere.log"
DYLD_INSERT_LIBRARIES="$OUT/libhdspath.dylib" "$OUT/proba_hdspath" /usr/share/enigma2/skin_default/pal.png /etc/enigma2
echo "proba_hdspath (cu DYLD_INSERT_LIBRARIES): cod $?"
# NU DYLD_INSERT_LIBRARIES (rularea 10: sleep/screencapture, arm64e, cad la o biblioteca arm64 inserata)
nm -u "$OUT/enigma2" | grep -E "^_(fopen|open|stat|lstat|opendir|access)" | tr '\n' ' '; echo
export HDS_PATH_JURNAL=1
./enigma2 > "$OUT/enigma2-consola.log" 2>&1 &
P=$!
echo "pornit pid $P"
for t in 5 15 30 $SEC; do
  sleep $(( t - ${prev:-0} )); prev=$t
  if ! kill -0 $P 2>/dev/null; then echo "enigma2 A IESIT inainte de $t s"; break; fi
  screencapture -x "$OUT/capturi/ecran-${t}s.png" && echo "captura ${t}s"
done
shift 2
for k in "$@"; do   # taste: osascript -e 'tell application "System Events" to key code N'
  osascript -e "tell application \"System Events\" to key code $k" 2>/dev/null; sleep 3
  screencapture -x "$OUT/capturi/tasta-$k.png"
done
# oprirea normala (SIGTERM, ca la Cmd+Q): trebuie sa se termine singur, fara kill -9
kill $P 2>/dev/null
for i in $(seq 1 15); do kill -0 $P 2>/dev/null || break; sleep 1; done
if kill -0 $P 2>/dev/null; then echo "OPRIREA SE AGATA dupa 15 s"; sample $P 3 -file "$OUT/oprire-sample.txt" >/dev/null 2>&1; kill -9 $P; fi
wait $P 2>/dev/null; echo "cod iesire $? (oprire normala dupa SIGTERM)"
tail -60 "$OUT/enigma2-consola.log"
