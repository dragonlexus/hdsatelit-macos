/* HD Satelit pentru macOS (MAC1312A, 13.12.2026): antetul pus inaintea surselor dvbfals (tunerul receptorului prin
 * retea, receptor/tuner-retea/pc/dvbfals din strat) cand se compileaza in libhdspath.dylib.
 * Pe Linux dvbfals.so se incarca cu LD_PRELOAD si inlocuieste open/close/ioctl; pe Mac interpunerea o face hdspath_mac.c,
 * deci punctele de intrare ale lui dvbfals.c primesc alte nume (hds_df_*) si sunt chemate de acolo. Scris de noi. */
#ifndef HDS_DVBFALS_MAC_H
#define HDS_DVBFALS_MAC_H
#include "hdsmac.h"
#include <sys/socket.h>
#include <pthread.h>
#include <stdio.h>
/* Darwin n-are SOCK_SEQPACKET pe socket-uri unix: datagramele unix pastreaza si ele o sectiune la un read */
#define SOCK_SEQPACKET SOCK_DGRAM
#ifndef O_TMPFILE
#define O_TMPFILE 0
#endif
#define SYS_gettid 0
#define syscall(n) ((long)pthread_mach_thread_np(pthread_self()))
/* memfd_create (fisierul /proc/bus/nim_sockets in memorie): un fisier temporar sters imediat */
#define MFD_CLOEXEC 1
#ifdef __cplusplus
extern "C"
#endif
int hds_mac_memfd(const char *nume, unsigned fl);
#define memfd_create(n, f) hds_mac_memfd((n), (f))
#ifdef HDS_DVBFALS_INTRARI
/* numai in dvbfals.c: punctele de intrare cu nume proprii (hdspath_mac.c le cheama). Antetele sistemului se includ
 * INAINTE de redenumire: Darwin declara open/fopen cu etichete de asamblare (__DARWIN_ALIAS_C), iar o declaratie
 * redenumita ar primi simbolul _open. Dupa aceasta, includerile din dvbfals.c sunt deja facute (garzi). */
#include <stdarg.h>
#include <stdlib.h>
#include <string.h>
#include <fcntl.h>
#include <unistd.h>
#include <errno.h>
#include <time.h>
#include <poll.h>
#include <dlfcn.h>
#include <sys/ioctl.h>
#include <sys/stat.h>
#include <sys/mman.h>
#include <sys/syscall.h>
#include <netinet/in.h>
#include <netinet/tcp.h>
#include <arpa/inet.h>
#define open hds_df_open
#define open64 hds_df_open64
#define openat hds_df_openat
#define openat64 hds_df_openat64
#define fopen hds_df_fopen
#define fopen64 hds_df_fopen64
#define __open_2 hds_df___open_2
#define __open64_2 hds_df___open64_2
#define __openat_2 hds_df___openat_2
#define __openat64_2 hds_df___openat64_2
#define access hds_df_access
#define euidaccess hds_df_euidaccess
#define eaccess hds_df_eaccess
#define faccessat hds_df_faccessat
#define close hds_df_close
#define ioctl hds_df_ioctl
#define __ioctl_time64 hds_df___ioctl_time64
/* prototipurile (dvbfals.c foloseste fopen in jurnal() inainte de definitia lui) */
FILE *hds_df_fopen(const char *p, const char *mod);
FILE *hds_df_fopen64(const char *p, const char *mod);
int hds_df_open(const char *p, int fl, ...);
int hds_df_open64(const char *p, int fl, ...);
int hds_df_openat(int d, const char *p, int fl, ...);
int hds_df_openat64(int d, const char *p, int fl, ...);
int hds_df_access(const char *p, int mod);
int hds_df_euidaccess(const char *p, int mod);
int hds_df_faccessat(int d, const char *p, int mod, int fl);
int hds_df_close(int fd);
int hds_df_ioctl(int fd, unsigned long req, ...);
#endif
/* SO_*BUFFORCE (Linux, cere CAP_NET_ADMIN) -> marimile obisnuite */
#ifndef SO_SNDBUFFORCE
#define SO_SNDBUFFORCE SO_SNDBUF
#define SO_RCVBUFFORCE SO_RCVBUF
#endif
/* numarul si tipul unui ioctl: pe Darwin, ca pe Linux, in octetii de jos (_IOC_NR = 0..7, _IOC_TYPE = 8..15) */
#ifndef _IOC_NR
#define _IOC_NR(n) ((unsigned)(n) & 0xff)
#endif
#ifndef _IOC_TYPE
#define _IOC_TYPE(n) (((unsigned)(n) >> 8) & 0xff)
#endif
#include <fcntl.h>
static inline int dup3(int a, int b, int fl)
{
	int r = dup2(a, b);
	if (r >= 0 && (fl & O_CLOEXEC))
		fcntl(r, F_SETFD, FD_CLOEXEC);
	return r;
}
#endif
