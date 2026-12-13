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
#endif
#endif
