#!/bin/bash
# HD Satelit pentru macOS (MAC1312A, 13.12.2026): construieste enigma2 nativ pe macOS (Apple Silicon arm64 sau Intel x86_64)
# cu bibliotecile din Homebrew, la fel ca HD Satelit Windows (MSYS2) si Linux: SDL2 pentru fereastra, GStreamer pentru
# IPTV/fisiere, Python 3 integrat. Ruleaza pe un Mac sau pe masinile macOS ale GitHub Actions (.github/workflows/macos.yml).
# Folosire: mac/tools/construieste_mac.sh <dosar sursa enigma2> <dosar skin/usr> <dosar iesire> [dosar dvbfals]
# (dvbfals = receptor/tuner-retea/pc/dvbfals din strat: tunerul receptorului prin retea; fara el programul merge cu IPTV)
# Iese: <iesire>/build (copia compilata), <iesire>/root (radacina programului: usr/lib/enigma2, usr/share/enigma2 ...),
#       <iesire>/make.log, <iesire>/enigma2 (binarul), <iesire>/libhdspath.dylib.
set -uo pipefail
export LC_ALL=C   # sed-ul BSD se opreste la octetii care nu sunt UTF-8 („illegal byte sequence”)
SRC=$(cd "${1:?sursa enigma2}" && pwd); SKIN=$(cd "${2:?skin/usr}" && pwd); OUT=${3:?iesire}
DVBF=${4:-}; [ -n "$DVBF" ] && DVBF=$(cd "$DVBF" && pwd)
mkdir -p "$OUT"; OUT=$(cd "$OUT" && pwd)
B=$OUT/build; ROOT=$OUT/root; DEPS=$OUT/deps
BREW=${HDS_PREFIX:-$(brew --prefix 2>/dev/null || echo /opt/local)}   # Homebrew (Apple Silicon) sau MacPorts (/opt/local, Intel)
PY=${HDS_PYTHON:-python3.14}
export PATH="$BREW/opt/gettext/bin:$BREW/opt/libtool/libexec/gnubin:$PATH"
export PKG_CONFIG_PATH="$DEPS/lib/pkgconfig:$BREW/opt/openssl@3/lib/pkgconfig:$BREW/opt/libxml2/lib/pkgconfig:$BREW/opt/jpeg-turbo/lib/pkgconfig:${PKG_CONFIG_PATH:-}"
NPROC=$(sysctl -n hw.ncpu)
command -v libtoolize >/dev/null || export LIBTOOLIZE=glibtoolize   # MacPorts are numai glibtoolize
echo "== $(date +%T) arhitectura $(uname -m), $(sw_vers -productVersion), Python $($PY -V 2>&1), $NPROC nuclee"

# 1. libdvbsi++ (oe-alliance), ca pe Windows: nu e in Homebrew
if [ ! -f "$DEPS/lib/pkgconfig/libdvbsi++.pc" ]; then
  echo "== $(date +%T) libdvbsi++"
  rm -rf "$OUT/libdvbsi"; git clone -q --depth 1 https://github.com/oe-alliance/libdvbsi.git "$OUT/libdvbsi" || exit 1
  (cd "$OUT/libdvbsi" && autoreconf -fi >/dev/null 2>&1 && ./configure -q --prefix="$DEPS" --disable-shared --enable-static >/dev/null && make -s -j$NPROC install >/dev/null) || { echo "libdvbsi++ CAZUT"; exit 1; }
fi

# 1b. giflib 5: enigma2 (lib/gdi/picload.cpp) cere API-ul giflib 5 (DGifOpenFileName cu eroare, DGifCloseFile cu eroare);
# MacPorts (Intel) are inca giflib 4.2.3. Daca antetul prefixului e mai vechi de 5, giflib 5.2.2 se construieste static in deps
# (si ca libungif, pe care configure il cauta intai), iar deps vine inaintea prefixului la compilare si la legare.
if [ "$(sed -n 's/^#define GIFLIB_MAJOR[[:space:]]*\([0-9]*\).*/\1/p' "$BREW/include/gif_lib.h" 2>/dev/null | head -1)" != 5 ] && [ ! -f "$DEPS/lib/libgif.a" ]; then
  echo "== $(date +%T) giflib 5 (prefixul are giflib $(grep -m1 GIFLIB_MAJOR "$BREW/include/gif_lib.h" 2>/dev/null | awk '{print $3}'))"
  rm -rf "$OUT/giflib"; mkdir -p "$OUT/giflib" "$DEPS/lib" "$DEPS/include"
  { curl -fsSL -o "$OUT/giflib.tgz" https://deb.debian.org/debian/pool/main/g/giflib/giflib_5.2.2.orig.tar.gz \
     || curl -fsSL -o "$OUT/giflib.tgz" "https://sourceforge.net/projects/giflib/files/giflib-5.2.2.tar.gz/download"; } && tar -xzf "$OUT/giflib.tgz" -C "$OUT/giflib" --strip-components 1 \
  && (cd "$OUT/giflib" && for f in dgif_lib egif_lib gifalloc gif_err gif_font gif_hash openbsd-reallocarray quantize; do cc -O2 -fPIC -c $f.c -o $f.o || exit 1; done \
      && ar rcs "$DEPS/lib/libgif.a" *.o && cp "$DEPS/lib/libgif.a" "$DEPS/lib/libungif.a" && cp gif_lib.h "$DEPS/include/") \
  && echo "giflib 5.2.2: construit" || echo "giflib 5.2.2: CAZUT (picload.cpp nu se va compila)"
fi

# 2. copia de compilare (sursa ramane neatinsa)
echo "== $(date +%T) copia de compilare"
rm -rf "$B"; mkdir -p "$B"; (cd "$SRC" && tar -c --exclude=.git .) | (cd "$B" && tar -x)
cd "$B"
# APFS nu deosebeste literele mari de mici: <Python.h> ar gasi lib/python/python.h, <SDL.h> lib/gdi/sdl.h (ca in unelte/win/sync.sh)
mv lib/python/python.h lib/python/hdspython.h
grep -rlE "lib/python/python\.h|\"python\.h\"|<python\.h>" --include=*.cpp --include=*.h --include=*.i --include=*.am --include=*.in --include=Makefile* . 2>/dev/null | xargs sed -i '' -E 's#lib/python/python\.h#lib/python/hdspython.h#g; s#"python\.h"#"hdspython.h"#g'
mv lib/gdi/sdl.h lib/gdi/hdssdl.h
grep -rlE "lib/gdi/sdl\.h|\"sdl\.h\"" --include=*.cpp --include=*.h --include=*.am --include=*.in --include=Makefile* . 2>/dev/null | xargs sed -i '' -E 's#lib/gdi/sdl\.h#lib/gdi/hdssdl.h#g; s#"sdl\.h"#"hdssdl.h"#g'
# uneltele numai pentru Linux (libopen = LD_PRELOAD pentru receptor, stick-ul de pornire cu mount, cautarea oarba cu
# sigtimedwait) nu se construiesc pe Mac; altfel `make install` se opreste la ele si radacina ramane fara date
sed -i '' -e 's#^lib_LTLIBRARIES += tools/libopen.la#lib_LTLIBRARIES +=#' -e 's#^bin_PROGRAMS += tools/hds-blindscan tools/hds-pornire-stick#bin_PROGRAMS +=#' tools/Makefile.am
# ld-ul Apple n-are --whole-archive: -force_load pe fiecare arhiva
sed -i '' 's#-Wl,--export-dynamic#-Wl,-export_dynamic#' main/Makefile.am
sed -i '' -E 's#-Wl,--whole-archive \$\(main_enigma2_LDADD_WHOLE\) -Wl,--no-whole-archive#$(foreach a,$(main_enigma2_LDADD_WHOLE),-Wl,-force_load,$(a))#' main/Makefile.am
# antetele Linux (linux/dvb, linux/input...) scrise de noi pentru Windows; fb.h si kd.h au variante macOS in mac/include
INC=$OUT/include; rm -rf "$INC"; mkdir -p "$INC"; cp -R "$B/mac/include/." "$INC/"
for f in $(cd "$B/win/include" && find linux -type f); do [ -f "$INC/$f" ] || { mkdir -p "$INC/$(dirname $f)"; cp "$B/win/include/$f" "$INC/$f"; }; done

# 3. configure
echo "== $(date +%T) configure"
autoreconf -fi > "$OUT/autoreconf.log" 2>&1 || { tail -30 "$OUT/autoreconf.log"; exit 1; }
grep -q " -Werror " configure && sed -i '' "s/ -Werror / -Wno-format /g" configure.ac configure
export PYTHON=$($PY -c 'import sys; print(sys.executable)')
# enigma2 trebuie legat de ACELASI Python care intra in pachet (python-3.x-embed.pc al lui, nu python3-embed implicit din Homebrew)
PYV=$($PY -c 'import sys; print("%d.%d" % sys.version_info[:2])'); PYPC=$($PY -c 'import sysconfig; print(sysconfig.get_config_var("LIBPC") or "")')
export PKG_CONFIG_PATH="$PYPC:$BREW/opt/python@$PYV/lib/pkgconfig:$PKG_CONFIG_PATH"
pkg-config --modversion python-$PYV-embed | xargs echo "python-$PYV-embed:"
GIFI=""; GIFL=""; [ -f "$DEPS/lib/libgif.a" ] && { GIFI="-I$DEPS/include"; GIFL="-L$DEPS/lib"; }
CPPF="-I$INC -include $INC/hdsmac.h $GIFI -I$BREW/include -I$BREW/include/SDL2 -I$BREW/opt/jpeg-turbo/include -I$BREW/opt/giflib/include -DSDL_MAIN_HANDLED -D_DARWIN_C_SOURCE"
LDF="$GIFL -L$BREW/lib -L$BREW/opt/jpeg-turbo/lib -L$BREW/opt/giflib/lib"
./configure --prefix=/usr --sysconfdir=/etc --localstatedir=/var \
  CPPFLAGS="$CPPF" CFLAGS="-O2 -g0" CXXFLAGS="-O2 -g0 -fpermissive -Wno-error -Wno-c++11-narrowing -Wno-register -Wno-deprecated-declarations -Wno-macro-redefined -Wno-unknown-warning-option" LDFLAGS="$LDF" \
  --with-libsdl=yes --with-boxtype=hdspc --with-gstreamer=yes > "$OUT/configure.log" 2>&1 || { tail -40 "$OUT/configure.log"; cp config.log "$OUT/"; exit 1; }
cp config.log "$OUT/"

# 4. make -k: o singura rulare aduna toate erorile
echo "== $(date +%T) make"
make -k -j$NPROC > "$OUT/make.log" 2>&1
echo "erori de compilare: $(grep -c ' error:' "$OUT/make.log")"
grep ' error:' "$OUT/make.log" | sed -E 's#^.*/build/##' | sort | uniq | head -150 > "$OUT/erori.txt"

# 5. stratul macOS: hdsmac (functiile Linux lipsa), firul principal (main), libhdspath.dylib (caile), apoi legarea
echo "== $(date +%T) stratul macOS si legarea"
c++ -O2 -std=c++17 -I"$INC" -include "$INC/hdsmac.h" -c mac/src/hdsmac.cpp -o "$OUT/hdsmac.o" || exit 1
c++ -O2 -std=c++17 -c mac/src/hdsmac_fir.cpp -o "$OUT/hdsmac_fir.o" || exit 1
# libhdspath.dylib: caile (hdspath_mac.c) + functiile Linux lipsa (hdsmac.cpp) + tunerul din retea (dvbfals), daca se compileaza
TUN=""; TUNO=""
if [ -n "$DVBF" ]; then
  ok=1; TF="-O2 -std=gnu11 -w -I$INC -I$B/mac/src -include $B/mac/src/dvbfals_mac.h -I$DVBF"
  cc $TF -DHDS_DVBFALS_INTRARI -c "$DVBF/dvbfals.c" -o "$OUT/df-dvbfals.o" > "$OUT/dvbfals.log" 2>&1 || ok=0
  for s in legatura sha256 json decodor; do cc $TF -c "$DVBF/$s.c" -o "$OUT/df-$s.o" >> "$OUT/dvbfals.log" 2>&1 || ok=0; done
  if [ $ok = 1 ]; then TUN="-DHDS_CU_TUNER"; TUNO="$OUT/df-*.o"; echo "tunerul din retea (dvbfals): compilat"
  else echo "tunerul din retea (dvbfals): NU se compileaza, programul merge fara el"; grep -E "error" "$OUT/dvbfals.log" | head -20; fi
fi
cc -O2 $TUN -I"$INC" -c mac/src/hdspath_mac.c -o "$OUT/hdspath.o" || exit 1
c++ -O2 -dynamiclib -install_name @rpath/libhdspath.dylib "$OUT/hdspath.o" "$OUT/hdsmac.o" $TUNO -o "$OUT/libhdspath.dylib" > "$OUT/libhdspath.log" 2>&1 || { cat "$OUT/libhdspath.log" | head -30; exit 1; }
# python3 al pachetului (procesele Python separate ale interfetei), legat de acelasi Python si de libhdspath (caile)
cc -O2 $(pkg-config --cflags python-$PYV-embed) mac/src/python3_mac.c -o "$OUT/python3" $(pkg-config --libs python-$PYV-embed) \
  -L"$OUT" -lhdspath -Wl,-rpath,@executable_path/../Frameworks > "$OUT/python3.log" 2>&1 && echo "python3 al pachetului: compilat" \
  || { echo "python3 al pachetului: NU se compileaza"; head -20 "$OUT/python3.log"; }
rm -f main/enigma2
make -o Makefile -o config.status main/enigma2 LDFLAGS="$LDF $OUT/hdsmac_fir.o -L$OUT -lhdspath -Wl,-rpath,@executable_path -Wl,-rpath,@executable_path/../Frameworks -framework CoreFoundation" > "$OUT/liga.log" 2>&1
tail -5 "$OUT/liga.log"
grep -E "Undefined symbols|ld: " -A40 "$OUT/liga.log" | head -80 > "$OUT/liga-erori.txt"
[ -f main/enigma2 ] || { echo "LEGAREA A CAZUT"; cat "$OUT/liga-erori.txt" | head -60; exit 2; }
cp main/enigma2 "$OUT/enigma2"

# 6. radacina programului: make install + tema HD Satelit (skin/usr din strat) + traducerile
echo "== $(date +%T) radacina"
rm -rf "$ROOT"; make -k install DESTDIR="$ROOT" > "$OUT/install.log" 2>&1; echo "install: $(grep -c 'Error [0-9]' "$OUT/install.log") erori"
for f in usr/share/enigma2/skin_default/pal.png usr/lib/enigma2/python/mytest.py usr/share/fonts; do [ -e "$ROOT/$f" ] && echo "radacina: $f da" || echo "radacina: $f LIPSESTE"; done
cp -R "$SKIN/." "$ROOT/usr/"
cp mytest.py "$ROOT/usr/lib/enigma2/python/" 2>/dev/null
for po in po/*.po; do c=$(basename "$po" .po); mkdir -p "$ROOT/usr/share/enigma2/po/$c/LC_MESSAGES"; msgfmt -o "$ROOT/usr/share/enigma2/po/$c/LC_MESSAGES/enigma2.mo" "$po" 2>/dev/null; done
rm -f "$ROOT/usr/bin/enigma2"
echo "== $(date +%T) gata: $(du -sh "$ROOT" | cut -f1) radacina"
