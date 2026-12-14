#!/usr/bin/env python3
# HD Satelit pentru macOS (MAC1312A): aduna in Contents/Frameworks toate bibliotecile Homebrew de care depind enigma2,
# modulele Python compilate si pluginurile GStreamer, si rescrie legaturile spre @executable_path/../Frameworks.
# Inlocuieste dylibbundler, care intreaba omul (stdin) cand nu gaseste o biblioteca si se agata pe masina de constructie.
# Folosire: aduna_biblioteci.py <Contents> <prefix Homebrew> <fisier Mach-O | dosar> ...
import os, re, shutil, subprocess, sys

C, BREW = sys.argv[1], os.path.realpath(sys.argv[2])
FW = os.path.join(C, 'Frameworks')
os.makedirs(FW, exist_ok=True)
DEST = '@executable_path/../Frameworks/'
PREFIXE = (BREW, '/usr/local/', '/opt/homebrew/')


def macho(p):
    try:
        with open(p, 'rb') as f:
            m = f.read(4)
        return m in (b'\xcf\xfa\xed\xfe', b'\xca\xfe\xba\xbe', b'\xce\xfa\xed\xfe')
    except OSError:
        return False


def legaturi(p):
    o = subprocess.run(['otool', '-L', p], capture_output=True, text=True).stdout.splitlines()[1:]
    return [l.strip().split(' (')[0] for l in o if l.strip()]


def rpaths(p):
    o = subprocess.run(['otool', '-l', p], capture_output=True, text=True).stdout
    return re.findall(r'cmd LC_RPATH\n\s+cmdsize \d+\n\s+path (.+?) \(offset', o)


def rezolva(dep, cine):
    d = os.path.dirname(cine)
    if dep.startswith('@loader_path/'):
        return os.path.normpath(os.path.join(d, dep[13:]))
    if dep.startswith('@rpath/'):
        for r in rpaths(cine) + [BREW + '/lib']:
            r = r.replace('@loader_path', d)
            c = os.path.join(r, dep[7:])
            if os.path.exists(c):
                return os.path.realpath(c)
        return None
    return dep


def de_adus(cale):
    return cale and cale.startswith(PREFIXE) and not cale.startswith(os.path.realpath(C))


vazute, coada, schimbari = {}, [], []
sursa_nume = {}   # nume in Frameworks -> fisierul real (doua biblioteci cu acelasi nume, de ex. Python 3.14 si 3.15, nu se calca)
for a in sys.argv[3:]:
    if os.path.isdir(a):
        for r, _, fs in os.walk(a):
            coada += [os.path.join(r, f) for f in fs if macho(os.path.join(r, f))]
    elif macho(a):
        coada.append(a)
lipsa = []
import time
_t0 = time.time()
while coada:
    p = coada.pop()
    if p in vazute:
        continue
    vazute[p] = 1
    if len(vazute) % 200 == 0:   # mersul (MacPorts pe Intel: arborele mare, pasul a depasit 25 min in rularea 23)
        print('  ... %d fisiere vazute, %d in coada, %d in Frameworks, %.0f s' % (len(vazute), len(coada), len(os.listdir(FW)), time.time() - _t0), flush=True)
    sch = []
    for dep in legaturi(p):
        if dep.startswith(('/usr/lib/', '/System/', DEST)):
            continue
        real = rezolva(dep, p)
        if real is None:
            if dep.startswith('@rpath/') and os.path.exists(os.path.join(FW, os.path.basename(dep))):
                sch.append((dep, DEST + os.path.basename(dep)))
            elif not dep.startswith('@'):
                lipsa.append((p, dep))
            continue
        if not de_adus(os.path.realpath(real)) and not dep.startswith('@rpath/'):
            continue
        real = os.path.realpath(real)
        nume = os.path.basename(dep) if dep.startswith('@rpath/') else os.path.basename(real)
        if sursa_nume.get(nume, real) != real:
            m = re.search(r'/Versions/([^/]+)/', real)
            nume = '%s-%s' % (m.group(1) if m else str(len(sursa_nume)), nume)
        sursa_nume.setdefault(nume, real)
        tinta = os.path.join(FW, nume)
        if not os.path.exists(tinta):
            shutil.copy2(real, tinta)
            os.chmod(tinta, 0o755)
            coada.append(tinta)
        sch.append((dep, DEST + nume))
    if sch or p.startswith(FW):
        c = ['install_name_tool']
        for v, n in sch:
            c += ['-change', v, n]
        if p.startswith(FW):
            c += ['-id', DEST + os.path.basename(p)]
        for r in rpaths(p):
            if r.startswith(PREFIXE):
                c += ['-delete_rpath', r]
        c.append(p)
        if len(c) > 2:
            r = subprocess.run(c, capture_output=True, text=True)
            if r.returncode:
                print('install_name_tool %s: %s' % (p, r.stderr.strip()[:300]))
print('fisiere Mach-O: %d, biblioteci in Frameworks: %d, negasite: %d' % (len(vazute), len(os.listdir(FW)), len(lipsa)))
for p, d in lipsa[:30]:
    print('  NEGASIT %s <- %s' % (d, p))
