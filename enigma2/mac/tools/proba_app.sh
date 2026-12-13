#!/bin/bash
# HD Satelit pentru macOS (MAC1312A): proba pachetului ca la om. Monteaza .dmg-ul, copiaza aplicatia in /Applications,
# o porneste cu `open` (fara variabile de mediu de la constructie: totul trebuie sa vina din .app), face capturi, apoi
# arata ce spune Gatekeeper (spctl) despre o aplicatie descarcata (atributul de carantina).
# Optional: un canal IPTV dintr-un flux generat local cu ffmpeg (HDS_IPTV=1): buchet cu 127.0.0.1:8090/canal.ts.
# Folosire: mac/tools/proba_app.sh <dosar iesire> [secunde]
set -uo pipefail
OUT=$(cd "${1:?iesire}" && pwd); SEC=${2:-70}
D=$(ls "$OUT"/HDSatelit-*-macOS-*.dmg | head -1); [ -f "$D" ] || { echo "fara .dmg"; exit 1; }
mkdir -p "$OUT/capturi"
M=$(hdiutil attach -nobrowse -readonly "$D" | awk -F'\t' '/\/Volumes\//{print $NF}' | tail -1)
echo "montat: $M"; ls -la "$M"
rm -rf "/Applications/HD Satelit.app"; cp -R "$M/HD Satelit.app" /Applications/; hdiutil detach "$M" -quiet
DATA="$HOME/Library/Application Support/HD Satelit"; rm -rf "$DATA"
if [ "${HDS_IPTV:-0}" = 1 ]; then
  # flux TS generat local (culori + ton), servit prin HTTP: un canal IPTV fara nicio dependenta din afara
  mkdir -p "$OUT/iptv"; ffmpeg -loglevel error -f lavfi -i testsrc2=size=1280x720:rate=25 -f lavfi -i sine=frequency=440 -t 600 \
    -c:v libx264 -preset ultrafast -g 25 -c:a aac -f mpegts "$OUT/iptv/canal.ts" &
  sleep 8; (cd "$OUT/iptv" && python3 -m http.server 8090 >/dev/null 2>&1 &)
  mkdir -p "$DATA/root/etc/enigma2"
  printf '#NAME Favorite (TV)\n#SERVICE 1:7:1:0:0:0:0:0:0:0:FROM BOUQUET "userbouquet.proba.tv" ORDER BY bouquet\n' > "$DATA/root/etc/enigma2/bouquets.tv"
  printf '#NAME Proba Mac\n#SERVICE 4097:0:1:1:0:0:0:0:0:0:http%%3a//127.0.0.1%%3a8090/canal.ts:Canal de proba\n#DESCRIPTION Canal de proba\n' > "$DATA/root/etc/enigma2/userbouquet.proba.tv"
fi
# fara expertul primei porniri (probele trimit taste direct in lista de canale)
mkdir -p "$DATA/root/etc/enigma2"
printf 'config.misc.firstrun=false\nconfig.misc.languageselected=true\nconfig.misc.videowizardenabled=false\n' >> "$DATA/root/etc/enigma2/settings"
open "/Applications/HD Satelit.app"
for t in 8 20 40 $SEC; do
  sleep $(( t - ${prev:-0} )); prev=$t
  pgrep -f "HD Satelit.app/Contents/MacOS/enigma2" >/dev/null || { echo "enigma2 nu ruleaza la $t s"; }
  screencapture -x "$OUT/capturi/app-${t}s.png" && echo "captura app ${t}s"
done
if [ "${HDS_IPTV:-0}" = 1 ]; then
  # OK pe lista (Favorite) si OK pe canal: tastele Return
  for k in 36 36 36; do osascript -e "tell application \"System Events\" to key code $k" 2>>"$OUT/osascript.log"; sleep 4; done
  sleep 15; screencapture -x "$OUT/capturi/app-iptv.png"; echo "captura IPTV"
fi
L="$DATA/root/home/root/logs/enigma2-consola.log"; cp "$L" "$OUT/app-consola.log" 2>/dev/null
tail -40 "$OUT/app-consola.log" 2>/dev/null
pkill -f "HD Satelit.app/Contents/MacOS/enigma2"
# Gatekeeper: aplicatia descarcata are carantina; fara semnatura Apple, spctl o respinge (omul o deschide o data din Setari)
xattr -w com.apple.quarantine "0081;$(printf %x $(date +%s));Safari;" "/Applications/HD Satelit.app"
spctl --assess --type execute -vv "/Applications/HD Satelit.app" 2>&1 | tee "$OUT/gatekeeper.txt"
codesign -dv "/Applications/HD Satelit.app" 2>&1 | tee -a "$OUT/gatekeeper.txt"
