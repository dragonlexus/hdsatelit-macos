/* HD Satelit pentru macOS (MAC1312A, 13.12.2026): python3 al pachetului (Contents/MacOS/python3). Interfata porneste
 * procese Python separate (scrierea setarilor, culegerea canalelor, modulele de acces: Tools/HdsModuleProces.py,
 * Components/HdsCulegereProces.py), ca pe receptor (/usr/bin/python3) si pe Windows (python.exe langa prefix). Pe Mac
 * nu putem folosi /usr/bin/python3 (fara Command Line Tools deschide fereastra de instalare) si nici alt Python al
 * omului (alta versiune decat biblioteca din pachet). Acesta e acelasi Python 3.14 ca al enigma2, legat de
 * libhdspath.dylib, deci copiii vad aceleasi cai (/etc/enigma2, /usr/lib/enigma2...) ca interfata. Scris de noi. */
#include <Python.h>

int main(int argc, char **argv)
{
	return Py_BytesMain(argc, argv);
}
