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
mkdir -p "$DATA/root/etc/enigma2"
# datele de inceput ale pachetului (lansatorul le copiaza numai cand lipsesc setarile; aici le punem inainte de setarile probei)
cp -R "/Applications/HD Satelit.app/Contents/Resources/radacina/usr/share/hdsatelit/seed/etc/." "$DATA/root/etc/" 2>/dev/null
# fara expertul primei porniri
printf 'config.misc.firstrun=false\nconfig.misc.languageselected=true\nconfig.misc.videowizardenabled=false\nconfig.hdsatelit.cautaSetariAnuntat=true\n' >> "$DATA/root/etc/enigma2/settings"
if [ "${HDS_IPTV:-0}" = 1 ]; then
  # flux TS generat local (culori testsrc2 + ton), servit prin HTTP de Python-ul sistemului: un canal IPTV fara nimic din afara.
  # Canalul se porneste fara taste: e ultimul canal din setari (config.tv.lastservice/lastroot), ca in proba WIN1112B.
  mkdir -p "$OUT/iptv"; ffmpeg -loglevel error -y -f lavfi -i testsrc2=size=1280x720:rate=25 -f lavfi -i sine=frequency=440:sample_rate=48000 -t 300 \
    -af volume=0.05 -c:v libx264 -preset ultrafast -g 25 -b:v 2M -c:a aac -b:a 128k -f mpegts "$OUT/iptv/canal.ts"
  (cd "$OUT/iptv" && /usr/bin/python3 -m http.server 8090 --bind 127.0.0.1 > "$OUT/http.log" 2>&1 &)
  sleep 3; curl -s -o /dev/null -w "serverul de proba: HTTP %{http_code}, %{size_download} octeti\n" -r 0-99999 http://127.0.0.1:8090/canal.ts
  REF="4097:0:1:0:0:0:0:0:0:0:http%3a//127.0.0.1%3a8090/canal.ts:Canal de proba"
  printf '#NAME Favorite (TV)\n#SERVICE 1:7:1:0:0:0:0:0:0:0:FROM BOUQUET "userbouquet.proba.tv" ORDER BY bouquet\n' > "$DATA/root/etc/enigma2/bouquets.tv"
  printf '#NAME Proba Mac\n#SERVICE %s\n#DESCRIPTION Canal de proba\n' "$REF" > "$DATA/root/etc/enigma2/userbouquet.proba.tv"
  echo "config.tv.lastservice=$REF" >> "$DATA/root/etc/enigma2/settings"
  echo 'config.tv.lastroot=1:7:1:0:0:0:0:0:0:0:FROM BOUQUET "userbouquet.proba.tv" ORDER BY bouquet;' >> "$DATA/root/etc/enigma2/settings"
fi
# aplicatia trebuie sa mearga fara Homebrew (ca la om): prefixul se ascunde cat ruleaza, si se pune la loc la iesire
PREF=${HDS_PREFIX:-$(brew --prefix 2>/dev/null)}
if [ -n "$PREF" ] && [ -d "$PREF" ]; then
  sudo mv "$PREF" "$PREF.ascuns" && echo "prefixul $PREF ascuns" && trap 'sudo mv "$PREF.ascuns" "$PREF" && echo "prefixul pus la loc"' EXIT
fi
open "/Applications/HD Satelit.app"
for t in 8 20 40 $SEC; do
  sleep $(( t - ${prev:-0} )); prev=$t
  pgrep -f "HD Satelit.app/Contents/MacOS/enigma2" >/dev/null || { echo "enigma2 nu ruleaza la $t s"; }
  screencapture -x "$OUT/capturi/app-${t}s.png" && echo "captura app ${t}s"
done
[ "${HDS_IPTV:-0}" = 1 ] && { grep -c "GET /canal.ts" "$OUT/http.log" | xargs echo "cereri HTTP ale canalului:"; }
LOGS="$DATA/root/home/root/logs"
# oprirea: cum o cere omul (fel=term: SIGTERM, ca la deconectare; fel=quit: Cmd+Q / meniul HD Satelit > Quit, prin AppleScript).
# Asteapta 25 s (paza iesirii din mytest.py inchide singura dupa 15 s si scrie stivele in enigma2-stive-iesire.txt); daca tot
# ruleaza: sample, stivele Python la SIGUSR1 (enigma2-stive-mac.txt), apoi kill -9. Jurnalele se copiaza DUPA oprire.
opreste() {
  local fel=$1 et=$2 PA i
  PA=$(pgrep -f "HD Satelit.app/Contents/MacOS/enigma2" | head -1)
  [ -n "$PA" ] || { echo "OPRIRE $et: enigma2 nu mai rula"; return; }
  ps -Eww -o command= -p $PA | tr ' ' '\n' | grep -E '^[A-Z_][A-Z0-9_]*=' | grep -vE '^(SSH|GITHUB|RUNNER|ACTIONS)_' | sort > "$OUT/mediu-enigma2-$et.txt"
  echo "mediul enigma2 ($et): $(wc -l < "$OUT/mediu-enigma2-$et.txt") variabile"; grep -E '^(PYTHON|PATH|HDS_|DYLD|HOME|TMPDIR|LANG|LC_)' "$OUT/mediu-enigma2-$et.txt"
  if [ "$fel" = quit ]; then osascript -e 'tell application "HD Satelit" to quit' > "$OUT/osascript-$et.log" 2>&1 || kill -TERM $PA
  else kill -TERM $PA; fi
  for i in $(seq 1 25); do kill -0 $PA 2>/dev/null || break; sleep 1; done
  if kill -0 $PA 2>/dev/null; then
    echo "OPRIRE $et ($fel): SE AGATA dupa 25 s"; sample $PA 3 -file "$OUT/oprire-$et-sample.txt" >/dev/null 2>&1
    kill -USR1 $PA; sleep 3; kill -9 $PA
  else
    echo "OPRIRE $et ($fel): procesul s-a terminat in ${i} s"
  fi
  sleep 1
  mkdir -p "$OUT/date-app-$et"; cp -R "$LOGS" "$OUT/date-app-$et/" 2>/dev/null
  for f in enigma2-stive-iesire.txt enigma2-stive-mac.txt; do
    [ -s "$LOGS/$f" ] && { echo "--- $f ($et)"; head -80 "$LOGS/$f"; }
  done
  [ -s "$LOGS/python3-copii.log" ] && { echo "--- python3-copii.log ($et)"; grep -vE '^[0-9T:-]+Z pid=' "$LOGS/python3-copii.log" | sort | uniq -c | sort -rn | head -40; grep -cE '^[0-9T:-]+Z pid=' "$LOGS/python3-copii.log" | xargs echo "porniri de copii:"; }
  grep -E "paza iesirii|stivele pe macOS" "$LOGS/hds-interfata.log" "$LOGS/enigma2-consola.log" 2>/dev/null | tail -5
  echo "Permission denied in jurnal: $(cat "$LOGS"/hds-interfata.log 2>/dev/null | grep -c 'Permission denied')"
  echo "Python separat lipsa: $(cat "$LOGS"/hds-interfata.log 2>/dev/null | grep -c 'interpretorul Python separat lipseste'), Cititor inchis: $(cat "$LOGS"/hds-interfata.log 2>/dev/null | grep -c 'Cititor inchis'), scrierea setarilor in fundal cazuta: $(cat "$LOGS"/hds-interfata.log 2>/dev/null | grep -c 'Background settings write failed')"
}
L="$LOGS/enigma2-consola.log"
grep -iE "servicemp3|gst|playing|error|Traceback|eDVBServicePlay|SDL" "$L" | tail -40
opreste term iptv
cp "$L" "$OUT/app-consola.log" 2>/dev/null
cp ~/Library/Logs/DiagnosticReports/*enigma2* ~/Library/Logs/DiagnosticReports/*HDSatelit* "$OUT/date-app-iptv/" 2>/dev/null
# python3 al pachetului: aceeasi cale pe care o cheama interfata (cu mediul lansatorului)
P3="/Applications/HD Satelit.app/Contents/Resources/python/bin/python3"
[ -x "$P3" ] && PYTHONHOME="/Applications/HD Satelit.app/Contents/Resources/python" "$P3" -c 'import sys, ssl, json, sqlite3; print("python3 al pachetului:", sys.version.split()[0], sys.executable)' 2>&1 | tail -2 || echo "python3 al pachetului: LIPSESTE"
# ajutoarele Python ale interfetei, rulate cu mediul aplicatiei (lansatorul --comanda), cu stderr la vedere
A="/Applications/HD Satelit.app/Contents/MacOS/HDSatelit"
VP=/usr/lib/enigma2/python; RP="/Applications/HD Satelit.app/Contents/Resources/radacina/usr/lib/enigma2/python"
diag() { local et=$1; shift; echo "--- ajutor $et"; "$@" 2>&1 | tail -25; echo "--- cod ${PIPESTATUS[0]}"; }
diag "which" "$A" --comanda /bin/sh -c 'command -v python3 ionice nice; echo PYTHONPATH=$PYTHONPATH'
CERE='{"radacina":"/","generatie":1}'
for cp in "$RP" "$VP"; do
  echo "$CERE" | diag "plan-paza ($cp)" "$A" --comanda /usr/bin/env PYTHONPATH="$cp" /usr/bin/nice -n 19 python3 -B -m Components.HdsPazaScripturi --hds-proces
  echo '{}' | diag "cititor ($cp)" "$A" --comanda /usr/bin/env PYTHONPATH="$cp" python3 -B -X faulthandler -c 'import Tools.HdsModuleProces as M; M.serveste(); print("serveste: iesit")'
  diag "import ($cp)" "$A" --comanda /usr/bin/env PYTHONPATH="$cp" python3 -B -c 'import sys, os; print(sys.path[:3]); print(sorted(os.listdir("/usr/lib/enigma2/python"))[:5]); from Components import HdsModuleAcces; print("import ok")'
done
diag "ionice" "$A" --comanda ionice -c3 /bin/echo ionice-merge
# a doua pornire, fara canal: fundalul receptoarelor si setarile pastrate; oprita cu Cmd+Q (AppleScript)
sed -i '' '/^config.tv.lastservice=/d' "$DATA/root/etc/enigma2/settings" 2>/dev/null
open "/Applications/HD Satelit.app"; sleep 30; screencapture -x "$OUT/capturi/app-fara-canal-30s.png" && echo "captura app fara canal"
opreste quit fara-canal
# a treia pornire, tot fara canal, oprita cu SIGTERM (desparte IPTV de felul opririi)
open "/Applications/HD Satelit.app"; sleep 30
opreste term fara-canal-term
pkill -9 -f "HD Satelit.app/Contents/MacOS/enigma2"; sleep 2
# Gatekeeper: aplicatia descarcata are carantina; fara semnatura Apple, spctl o respinge (omul o deschide o data din Setari)
xattr -w com.apple.quarantine "0081;$(printf %x $(date +%s));Safari;" "/Applications/HD Satelit.app"
spctl --assess --type execute -vv "/Applications/HD Satelit.app" 2>&1 | tee "$OUT/gatekeeper.txt"
codesign -dv "/Applications/HD Satelit.app" 2>&1 | tee -a "$OUT/gatekeeper.txt"
