# HD Satelit pentru macOS

Aceeasi interfata enigma2 ca pe receptoare si ca HD Satelit Windows, Linux si OS, compilata nativ pentru macOS.
Merge pe Apple Silicon (arm64), cu bibliotecile din Homebrew, si pe Intel (x86_64), cu bibliotecile din MacPorts.

## Cum e facut
- `mac/include`: antetele Linux de care are nevoie enigma2 pe Darwin (hdsmac.h, eventfd, inotify, endian, byteswap, fb, kd). Antetele linux/dvb si linux/input se iau din `win/include` la constructie.
- `mac/src/hdsmac_fir.cpp`: main(). Cocoa cere fereastra si evenimentele pe firul principal, deci enigma2 (Python, eMain) ruleaza pe un fir al lui, iar bucla SDL (gSDLDC::thread) ruleaza pe firul principal. Legatura se face prin `eThread::runPeFirulPrincipal`.
- `mac/src/hdspath_mac.c`: libhdspath.dylib muta /etc/enigma2, /usr/share/enigma2, /media/hdd... in pachet (`HDS_APP`) si in datele omului (`HDS_DATA` = ~/Library/Application Support/HD Satelit), prin interpunere dyld. Ideea e aceeasi ca hdspath.so de pe Linux.
- Tunerul receptorului prin retea: dvbfals (receptor/tuner-retea/pc/dvbfals din strat) e compilat in aceeasi biblioteca. Se porneste numai cu `HDS_TUNER=adresa:port`.
- `mac/tools/construieste_mac.sh`: libdvbsi++, configure `--with-libsdl=yes --with-boxtype=hdspc --with-gstreamer=yes`, make, legarea, radacina.
- `mac/tools/impacheteaza_mac.sh`: face „HD Satelit.app” (bibliotecile in Frameworks cu `aduna_biblioteci.py`, Python integrat, pluginurile GStreamer, sigla de pornire si fundalul ca pe receptoare, semnare ad-hoc) si .dmg-ul pe un singur ecran.
- `mac/tools/proba_pornire.sh` si `mac/tools/proba_app.sh`: probele de pe masina macOS a GitHub Actions. proba_app.sh foloseste un canal IPTV din flux ffmpeg local, face capturi si verifica Gatekeeper.
- `mac/ci/macos.yml`: lucrarea GitHub Actions (depozitul public de constructie, trimis cu `unelte/mac/ci_mac.py` din hdsatelit-unelte).

## Cum se instaleaza (omul)
1. Deschizi `HDSatelit-<versiune>-macOS-arm64.dmg` (Mac cu Apple M1/M2/M3/M4..., macOS 15 Sequoia sau mai nou: bibliotecile Homebrew de pe masina de constructie cer 15.0) sau `-x86_64.dmg` (Mac cu Intel).
2. Tragi „HD Satelit” peste „Aplicatii”.
3. Prima deschidere: aplicatia nu e semnata de Apple, deci macOS o opreste o data.
   - Pe macOS 15 si mai noi: dai dublu clic, apoi „Gata”. Apoi Setari de sistem > Intimitate si securitate, jos, „Deschide oricum”, si scrii parola Mac-ului.
   - Pe macOS 14 si mai vechi: clic dreapta pe aplicatie > Deschide > Deschide.
4. De atunci aplicatia porneste normal. Setarile, listele si inregistrarile stau in ~/Library/Application Support/HD Satelit.
