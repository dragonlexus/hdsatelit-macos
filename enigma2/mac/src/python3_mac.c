/* HD Satelit pentru macOS (MAC1312A, 13.12.2026): python3 al pachetului (Contents/MacOS/python3). Interfata porneste
 * procese Python separate (scrierea setarilor, culegerea canalelor, modulele de acces: Tools/HdsModuleProces.py,
 * Components/HdsCulegereProces.py), ca pe receptor (/usr/bin/python3) si pe Windows (python.exe langa prefix). Pe Mac
 * nu putem folosi /usr/bin/python3 (fara Command Line Tools deschide fereastra de instalare) si nici alt Python al
 * omului (alta versiune decat biblioteca din pachet). Acesta e acelasi Python 3.14 ca al enigma2, legat de
 * libhdspath.dylib, deci copiii vad aceleasi cai (/etc/enigma2, /usr/lib/enigma2...) ca interfata. Scris de noi. */
#include <Python.h>
#include <fcntl.h>
#include <stdio.h>
#include <stdlib.h>
#include <sys/stat.h>
#include <time.h>
#include <unistd.h>

/* Interfata porneste ajutoarele cu stderr=DEVNULL: o cadere a lor („Cititor inchis”, CalledProcessError) nu lasa nicio
 * urma. Pe Mac, cand stderr e /dev/null, il ducem in <datele omului>/root/home/root/logs/python3-copii.log (se tine sub
 * 2 MB), cu un rand de inceput (ora, pid, argumentele). Iesirea standard (protocolul cu parintele) ramane neatinsa. */
static void stderr_in_jurnal(int argc, char **argv)
{
	struct stat e, n;
	const char *date = getenv("HDS_DATA");
	if (!date || fstat(2, &e) != 0 || stat("/dev/null", &n) != 0 || !S_ISCHR(e.st_mode) || e.st_rdev != n.st_rdev)
		return;
	char cale[4096];
	snprintf(cale, sizeof(cale), "%s/root/home/root/logs/python3-copii.log", date);
	struct stat j;
	if (stat(cale, &j) == 0 && j.st_size > 2 * 1024 * 1024) {
		char vechi[4200];
		snprintf(vechi, sizeof(vechi), "%s.1", cale);
		rename(cale, vechi);
	}
	int fd = open(cale, O_WRONLY | O_CREAT | O_APPEND, 0644);
	if (fd < 0)
		return;
	dup2(fd, 2);
	close(fd);
	time_t t = time(NULL);
	char ora[32];
	strftime(ora, sizeof(ora), "%Y-%m-%dT%H:%M:%SZ", gmtime(&t));
	fprintf(stderr, "%s pid=%d ppid=%d", ora, (int)getpid(), (int)getppid());
	for (int i = 1; i < argc && i < 12; i++)
		fprintf(stderr, " %s", argv[i]);
	fprintf(stderr, "\n");
}

int main(int argc, char **argv)
{
	stderr_in_jurnal(argc, argv);
	return Py_BytesMain(argc, argv);
}
