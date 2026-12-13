/* libhdspath.dylib (MAC1312A, 13.12.2026): pe macOS muta caile fixe ale lui enigma2 (/etc/enigma2, /usr/share/enigma2,
 * /media/hdd ...) in pachetul programului si in dosarul datelor omului. Pe Mac /usr e protejat de sistem (SIP) si /etc e
 * al sistemului, deci programul nu are voie sa scrie acolo. Aceeasi idee ca hdspath.so de pe HD Satelit Linux (LD_PRELOAD),
 * scrisa pentru dyld: tabelul de interpunere (__DATA,__interpose) al unei biblioteci legate de enigma2 face ca apelurile
 * open/stat/opendir/... din enigma2, din Python si din modulele lui sa treaca pe aici.
 *   HDS_APP  = radacina pachetului (usr/share/enigma2, usr/lib/enigma2 ...), numai citire
 *   HDS_DATA = radacina datelor omului (~/Library/Application Support/HD Satelit), scriere; caile merg in HDS_DATA/root
 * Fara HDS_APP/HDS_DATA nu face nimic. Scris de noi. */
#include <dlfcn.h>
#include <fcntl.h>
#include <stdarg.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <dirent.h>
#include <sys/stat.h>
#include <sys/param.h>
#include <sys/mount.h>
#include <sys/statvfs.h>
#include <sys/time.h>
#include <unistd.h>
#include <limits.h>
#include <sys/ioctl.h>

#define DYLD_INTERPOSE(_nou, _vechi) \
	__attribute__((used)) static struct { const void *nou; const void *vechi; } _interpose_##_vechi \
	__attribute__((section("__DATA,__interpose"))) = { (const void *)(unsigned long)&_nou, (const void *)(unsigned long)&_vechi };

/* rw: 0 = pachetul (citire), 1 = datele omului, 2 = intai datele, apoi pachetul, apoi gazda (citire; scrierea in date),
 *     3 = datele omului daca exista acolo sau la scriere, altfel calea gazdei (/etc: hosts, resolv.conf raman ale Mac-ului) */
struct regula { const char *pref; int rw; };
static const struct regula R[] = {
	{"/usr/share/enigma2", 2}, {"/usr/lib/enigma2", 2}, /* pachetul, cu ce scrie omul (pluginuri noi) peste el */ {"/usr/lib/enigma.info", 0}, {"/usr/share/keymaps", 0},
	{"/usr/share/meta", 0}, {"/usr/share/fonts", 0}, {"/usr/share/hdsatelit", 0}, {"/usr/lib/hds", 0}, {"/usr/share/locale", 0},
	{"/etc/enigma2", 1}, {"/etc/tuxbox", 1}, {"/usr/share/tuxbox", 1}, {"/etc/image-version", 1},
	{"/etc/hdsatelit", 1}, {"/etc/opkg", 1}, {"/etc/network", 1}, {"/media/hdd", 1}, {"/hdd", 1}, {"/home/root", 1}, {"/media/usb", 1},
	{"/var/lib/opkg", 1}, {"/var/lib/hdsatelit", 1}, {"/var/cache/opkg", 1}, {"/etc/softcam.key", 1},
	{"/usr/keys", 1}, {"/var/keys", 1}, {"/usr/emu_keys", 1}, {"/etc/tuxbox/config", 1}, {"/etc/hostname", 1},
	{"/etc/fstab", 1}, {"/etc/inetd.conf", 1}, {"/etc/cron", 1}, {"/etc/enigma2.sh", 1},
	{"/usr", 2}, {"/etc", 3}, {"/var/lib", 1}, {"/var/cache", 1}, {"/var/log", 1}, {"/var/volatile", 1},
	{"/run/opkg.lock", 1}, {"/proc", 3}, {"/sys", 3},
	/* semnele interfetei (bataia paznicului, portul web, primul ecran): pe Mac /var/run e numai al lui root (rularea 23,
	 * Errno 13). Ca /proc: scrierile merg in datele omului, citirile acolo cand fisierul exista, altfel ale sistemului
	 * (socket-urile sistemului din /var/run, de ex. mDNSResponder, raman neatinse) */
	{"/var/run", 3}, {"/run", 3}, {NULL, 0}
};
static const char *APP, *DATA; static int init;
static void ini(void) { if (init) return; init = 1; APP = getenv("HDS_APP"); DATA = getenv("HDS_DATA"); }
static int exista(const char *p) { struct stat s; return lstat(p, &s) == 0; }

static const char *map_mode(const char *p, char *buf, int scrie)
{
	ini();
	if (!p || p[0] != '/' || !APP || !DATA)
		return p;
	for (const struct regula *r = R; r->pref; r++) {
		size_t n = strlen(r->pref);
		if (strncmp(p, r->pref, n) || (p[n] != 0 && p[n] != '/'))
			continue;
		if (r->rw == 0) {
			snprintf(buf, PATH_MAX, "%s%s", APP, p);
			return buf;
		}
		snprintf(buf, PATH_MAX, "%s/root%s", DATA, p);
		if (r->rw == 1 || scrie)
			return buf;
		if (exista(buf))
			return buf;
		if (r->rw == 2) {
			snprintf(buf, PATH_MAX, "%s%s", APP, p);
			if (exista(buf))
				return buf;
		}
		return p;
	}
	return p;
}
static const char *map_simplu(const char *p, char *buf) { return map_mode(p, buf, 0); }
/* HDS_PATH_JURNAL=1: primele 300 de cai mutate, pe stderr (depanare) */
static const char *map(const char *p, char *buf)
{
	const char *r = map_simplu(p, buf);
	static int n = -1;
	if (n < 0) n = getenv("HDS_PATH_JURNAL") ? 0 : 1000000;
	if (n < 300 && p && p[0] == '/') { n++; fprintf(stderr, "[hdspath] %s -> %s%s\n", p, r, exista(r) ? "" : " (nu exista)"); }
	return r;
}

/* Tunerul receptorului prin retea (dvbfals din strat, compilat in aceeasi biblioteca cu -DHDS_CU_TUNER): /dev/dvb/...,
 * /proc/bus/nim_sockets si /sys/class/dvb sunt ale lui, iar close/ioctl trec prin el (fd-urile lui sunt socket-uri
 * adevarate, deci read/poll merg direct). Numai cand omul a ales un receptor (HDS_TUNER=adresa:port), ca pe Linux. */
#ifdef HDS_CU_TUNER
int hds_df_open(const char *p, int fl, ...);
int hds_df_close(int fd);
int hds_df_ioctl(int fd, unsigned long req, ...);
const char *hds_cale_model(const char *p);
static int tuner_activ(void)
{
	static int a = -1;
	if (a < 0) { const char *t = getenv("HDS_TUNER"); a = t && *t; }
	return a;
}
static int cale_tuner(const char *p)
{
	return p && (!strncmp(p, "/dev/dvb/", 9) || !strcmp(p, "/dev/dvb") || !strcmp(p, "/proc/bus/nim_sockets") ||
		!strncmp(p, "/sys/class/dvb", 14));
}
#define TUNER_MODEL(p) do { if (tuner_activ() && cale_tuner(p)) { const char *_m = hds_cale_model(p); if (_m) p = _m; } } while (0)
#else
#define TUNER_MODEL(p) do { } while (0)
#endif
#define M(p) TUNER_MODEL(p); char _b[PATH_MAX]; p = map(p, _b)
#define W(p) char _b[PATH_MAX]; p = map_mode(p, _b, 1)

static int h_open(const char *p, int f, ...)
{
	char _b[PATH_MAX]; mode_t m = 0;
	if (f & O_CREAT) { va_list a; va_start(a, f); m = (mode_t)va_arg(a, int); va_end(a); }
#ifdef HDS_CU_TUNER
	if (tuner_activ() && cale_tuner(p))
		return hds_df_open(p, f, m);
#endif
	p = (f & (O_WRONLY | O_RDWR | O_CREAT)) ? map_mode(p, _b, 1) : map(p, _b);
	return open(p, f, m);
}
static int h_openat(int d, const char *p, int f, ...)
{
	char _b[PATH_MAX]; mode_t m = 0;
	p = map_mode(p, _b, (f & (O_WRONLY | O_RDWR | O_CREAT)) != 0);
	if (f & O_CREAT) { va_list a; va_start(a, f); m = (mode_t)va_arg(a, int); va_end(a); }
	return openat(d, p, f, m);
}
static FILE *h_fopen(const char *p, const char *m) { char _b[PATH_MAX]; p = strpbrk(m, "wa+") ? map_mode(p, _b, 1) : map(p, _b); return fopen(p, m); }
static FILE *h_freopen(const char *p, const char *m, FILE *s) { char _b[PATH_MAX]; if (p) p = map_mode(p, _b, strpbrk(m, "wa+") != NULL); return freopen(p, m, s); }
static int h_stat(const char *p, struct stat *s) { M(p); return stat(p, s); }
static int h_lstat(const char *p, struct stat *s) { M(p); return lstat(p, s); }
static int h_fstatat(int d, const char *p, struct stat *s, int f) { M(p); return fstatat(d, p, s, f); }
static int h_access(const char *p, int m) { M(p); return access(p, m); }
#ifdef HDS_CU_TUNER
static int h_close(int fd) { return tuner_activ() ? hds_df_close(fd) : close(fd); }
static int h_ioctl(int fd, unsigned long req, ...)
{
	va_list a; va_start(a, req); void *arg = va_arg(a, void *); va_end(a);
	return tuner_activ() ? hds_df_ioctl(fd, req, arg) : ioctl(fd, req, arg);
}
#endif
static int h_faccessat(int d, const char *p, int m, int f) { M(p); return faccessat(d, p, m, f); }
static DIR *h_opendir(const char *p) { M(p); return opendir(p); }
static int h_mkdir(const char *p, mode_t m) { W(p); return mkdir(p, m); }
static int h_mkdirat(int d, const char *p, mode_t m) { W(p); return mkdirat(d, p, m); }
static int h_rmdir(const char *p) { W(p); return rmdir(p); }
static int h_unlink(const char *p) { W(p); return unlink(p); }
static int h_unlinkat(int d, const char *p, int f) { W(p); return unlinkat(d, p, f); }
static int h_chdir(const char *p) { M(p); return chdir(p); }
static int h_chmod(const char *p, mode_t m) { W(p); return chmod(p, m); }
static int h_truncate(const char *p, off_t l) { W(p); return truncate(p, l); }
static ssize_t h_readlink(const char *p, char *b, size_t n) { M(p); return readlink(p, b, n); }
static int h_symlink(const char *t, const char *p) { W(p); return symlink(t, p); }
static int h_statfs(const char *p, struct statfs *s) { M(p); return statfs(p, s); }
static int h_statvfs(const char *p, struct statvfs *s) { M(p); return statvfs(p, s); }
static int h_rename(const char *a, const char *b) { char x[PATH_MAX], y[PATH_MAX]; a = map_mode(a, x, 1); b = map_mode(b, y, 1); return rename(a, b); }
static char *h_realpath(const char *p, char *r) { M(p); return realpath(p, r); }
static int h_utimes(const char *p, const struct timeval t[2]) { W(p); return utimes(p, t); }
static int h_utimensat(int d, const char *p, const struct timespec t[2], int f) { W(p); return utimensat(d, p, t, f); }
static int h_chown(const char *p, uid_t u, gid_t g) { W(p); return chown(p, u, g); }
static int h_link(const char *a, const char *b) { char x[PATH_MAX], y[PATH_MAX]; a = map_mode(a, x, 1); b = map_mode(b, y, 1); return link(a, b); }

/* Prioritatea: pe Linux cea mai mica prioritate e nice 19, pe macOS 20. Ajutoarele Python pornite cu „nice -n 19” dintr-o
 * interfata deja mai jos (nice > 0) ajung pe Mac la 20, iar os.setpriority(PRIO_PROCESS, 0, 19) din ele (HdsModuleProces,
 * HdsPazaScripturi, HdsAdaptorModule) ar urca prioritatea, ce cere root: EACCES pe macOS (EPERM pe Linux), copilul iesea cu cod 1 („Cititor inchis”,
 * rularea 20). Ca pe Linux, unde 19 e deja capatul: o cerere de a ramane „cel putin atat de jos” cand procesul e deja mai jos
 * se considera facuta (rularea 21: macOS da EACCES, nu EPERM). Orice alta cerere merge la setpriority neschimbata. */
#include <errno.h>
#include <sys/resource.h>
static int h_setpriority(int which, id_t who, int prio)
{
	int r = setpriority(which, who, prio);
	if (r != 0 && (errno == EACCES || errno == EPERM) && which == PRIO_PROCESS && prio >= 0) {
		errno = 0;
		int acum = getpriority(which, who);
		if (errno == 0 && acum >= prio)
			return 0;
		errno = EACCES;
	}
	return r;
}
DYLD_INTERPOSE(h_setpriority, setpriority)

DYLD_INTERPOSE(h_open, open)
DYLD_INTERPOSE(h_openat, openat)
DYLD_INTERPOSE(h_fopen, fopen)
/* C++ (enigma2) si Python leaga variantele Darwin cu sufix (nm -u enigma2: _fopen$DARWIN_EXTSN), nu numai pe cele simple */
FILE *hds_fopen_extsn(const char *, const char *) __asm("_fopen$DARWIN_EXTSN");
char *hds_realpath_extsn(const char *, char *) __asm("_realpath$DARWIN_EXTSN");
static FILE *h_fopen_extsn(const char *p, const char *m) { char _b[PATH_MAX]; p = strpbrk(m, "wa+") ? map_mode(p, _b, 1) : map(p, _b); return hds_fopen_extsn(p, m); }
static char *h_realpath_extsn(const char *p, char *r) { M(p); return hds_realpath_extsn(p, r); }
DYLD_INTERPOSE(h_fopen_extsn, hds_fopen_extsn)
DYLD_INTERPOSE(h_realpath_extsn, hds_realpath_extsn)
DYLD_INTERPOSE(h_freopen, freopen)
DYLD_INTERPOSE(h_stat, stat)
DYLD_INTERPOSE(h_lstat, lstat)
DYLD_INTERPOSE(h_fstatat, fstatat)
DYLD_INTERPOSE(h_access, access)
DYLD_INTERPOSE(h_faccessat, faccessat)
DYLD_INTERPOSE(h_opendir, opendir)
DYLD_INTERPOSE(h_mkdir, mkdir)
DYLD_INTERPOSE(h_mkdirat, mkdirat)
DYLD_INTERPOSE(h_rmdir, rmdir)
DYLD_INTERPOSE(h_unlink, unlink)
DYLD_INTERPOSE(h_unlinkat, unlinkat)
DYLD_INTERPOSE(h_chdir, chdir)
DYLD_INTERPOSE(h_chmod, chmod)
DYLD_INTERPOSE(h_truncate, truncate)
DYLD_INTERPOSE(h_readlink, readlink)
DYLD_INTERPOSE(h_symlink, symlink)
DYLD_INTERPOSE(h_statfs, statfs)
DYLD_INTERPOSE(h_statvfs, statvfs)
DYLD_INTERPOSE(h_rename, rename)
DYLD_INTERPOSE(h_realpath, realpath)
/* dlopen NU se interpune: dyld cauta @loader_path/@rpath dupa imaginea care cheama, iar prin noi ar fi libhdspath (asa
 * sdl2-compat nu-si mai gasea SDL3). Python deschide modulele cu caile adevarate din sys.path. */
DYLD_INTERPOSE(h_utimes, utimes)
DYLD_INTERPOSE(h_utimensat, utimensat)
DYLD_INTERPOSE(h_chown, chown)
DYLD_INTERPOSE(h_link, link)
#ifdef HDS_CU_TUNER
DYLD_INTERPOSE(h_close, close)
DYLD_INTERPOSE(h_ioctl, ioctl)
#endif

/* proba fara enigma2 (mac/tools/proba_hdspath.sh): hds_path_proba("/etc/enigma2/settings") */
const char *hds_path_proba(const char *p, int scrie)
{
	static char b[PATH_MAX];
	return map_mode(p, b, scrie);
}
