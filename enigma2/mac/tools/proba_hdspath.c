/* HD Satelit pentru macOS (MAC1312A): proba libhdspath.dylib fara enigma2. Pentru fiecare cale data: unde o muta biblioteca
 * (hds_path_proba) si daca fopen/stat/opendir chemate de acest program ajung la fisier (adica interpunerea merge).
 * Folosire: HDS_APP=... HDS_DATA=... ./proba_hdspath /usr/share/enigma2/skin_default/pal.png /etc/enigma2 ... */
#include <stdio.h>
#include <sys/stat.h>
#include <dirent.h>
const char *hds_path_proba(const char *p, int scrie);
int main(int argc, char **argv)
{
	int rau = 0;
	for (int i = 1; i < argc; i++) {
		struct stat s;
		FILE *f = fopen(argv[i], "rb");
		DIR *d = opendir(argv[i]);
		int st = stat(argv[i], &s);
		printf("%s -> %s | fopen %s, stat %s, opendir %s\n", argv[i], hds_path_proba(argv[i], 0), f ? "da" : "NU",
		       st == 0 ? "da" : "NU", d ? "da" : "nu");
		if (st != 0)
			rau = 1;
		if (f)
			fclose(f);
		if (d)
			closedir(d);
	}
	return rau;
}
