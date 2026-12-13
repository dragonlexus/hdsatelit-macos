/* HD Satelit pentru macOS (MAC1312A, 13.12.2026): antetul pus inaintea fiecarui fisier (-include hdsmac.h).
 * macOS e POSIX ca Linux (fork/exec, semnale, pipe, socket-uri merg la fel); aici sunt numai lucrurile pe care
 * enigma2 le ia din glibc/Linux si pe care Darwin nu le are sau le are cu alt nume. Scris de noi. */
#ifndef HDS_MAC_H
#define HDS_MAC_H
#ifdef __APPLE__
#include <sys/types.h>
#include <sys/socket.h>
#include <fcntl.h>
#include <unistd.h>
#include <errno.h>
#include <stdint.h>
#include <pthread.h>
#include <sys/ioctl.h>   /* codificarea _IOW/_IOR a Darwin intai, pentru toate fisierele (antetele linux/ nu o mai schimba) */

/* Darwin are de la inceput fisiere si deplasari pe 64 de biti: variantele *64 din glibc sunt aceleasi functii */
#ifndef O_LARGEFILE
#define O_LARGEFILE 0
#endif
#define off64_t off_t
#define loff_t off_t
#define __off64_t off_t
#define lseek64 lseek
#define open64 open
#define fopen64 fopen
#define ftruncate64 ftruncate
#define pread64 pread
#define pwrite64 pwrite
#ifndef __x86_64__
/* pe Intel SDK-ul are inca struct stat64/statfs64 (vechi, cu inode pe 32 de biti): acolo nu le redenumim (rularea 12, Intel) */
#define stat64 stat
#define fstat64 fstat
#define lstat64 lstat
#define statfs64 statfs
#endif
#define dirent64 dirent
#define readdir64 readdir

/* socket-uri: fara MSG_NOSIGNAL (SIGPIPE se ignora la pornire, hdsmac_fir.cpp); fara SOCK_CLOEXEC/SOCK_NONBLOCK in socket() */
#ifndef MSG_NOSIGNAL
#define MSG_NOSIGNAL 0
#endif
#ifndef SOCK_CLOEXEC
#define SOCK_CLOEXEC 0x10000000
#endif
#ifndef SOCK_NONBLOCK
#define SOCK_NONBLOCK 0x20000000
#endif
#ifndef POSIX_FADV_DONTNEED
#define POSIX_FADV_NORMAL 0
#define POSIX_FADV_SEQUENTIAL 2
#define POSIX_FADV_WILLNEED 3
#define POSIX_FADV_DONTNEED 4
#endif
#ifndef TEMP_FAILURE_RETRY
#define TEMP_FAILURE_RETRY(e) ({ long _r; do _r = (long)(e); while (_r == -1L && errno == EINTR); _r; })
#endif
/* fdatasync nu e declarat pe Darwin: fsync scrie si datele */
#define fdatasync(fd) fsync(fd)
/* directiile _IOC Linux, cerute de EVIOCGNAME/EVIOCGBIT din linux/input.h (numai valori; macrourile _IOC sunt ale Darwin) */
#ifndef _IOC_NONE
#define _IOC_NONE 0U
#endif
#ifndef _IOC_WRITE
#define _IOC_WRITE 1U
#endif
#ifndef _IOC_READ
#define _IOC_READ 2U
#endif
/* ASSERT vine din lib/base/eerror.h; unele antete (smartptr.h) il folosesc in sabloane inainte sa fie inclus. gcc amana
 * cautarea numelui, clang nu: aici o varianta de rezerva, inlocuita de cea din eerror.h cand acesta e inclus */
#if defined(__cplusplus) && !defined(ASSERT)
#include <stdlib.h>
#define ASSERT(x) do { if (!(x)) abort(); } while (0)
#endif
#ifndef POSIX_FADV_RANDOM
#define POSIX_FADV_RANDOM 1
#endif
#ifndef SI_TKILL
#define SI_TKILL (-6)
#endif
#ifndef SIGPWR
#define SIGPWR 30
#endif

#ifdef __cplusplus
extern "C" {
#endif
/* socket() si accept4() cu SOCK_CLOEXEC/SOCK_NONBLOCK, pipe2(), posix_fadvise(): functii mici aici, in antet, ca sa
 * mearga si in uneltele C mici (fara legare de libhdspath) */
static inline void hds_mac_flaguri(int fd, int type)
{
	if (fd < 0)
		return;
	if (type & SOCK_CLOEXEC)
		fcntl(fd, F_SETFD, FD_CLOEXEC);
	if (type & SOCK_NONBLOCK)
		fcntl(fd, F_SETFL, fcntl(fd, F_GETFL) | O_NONBLOCK);
	int unu = 1; /* fara SIGPIPE la scrierea pe un socket inchis (MSG_NOSIGNAL de pe Linux) */
	setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &unu, sizeof(unu));
}
static inline int hds_mac_socket(int domain, int type, int protocol)
{
	int fd = socket(domain, type & ~(SOCK_CLOEXEC | SOCK_NONBLOCK), protocol);
	hds_mac_flaguri(fd, type);
	return fd;
}
static inline int hds_mac_socketpair(int domain, int type, int protocol, int sv[2])
{
	int r = socketpair(domain, type & ~(SOCK_CLOEXEC | SOCK_NONBLOCK), protocol, sv);
	if (r == 0) {
		hds_mac_flaguri(sv[0], type);
		hds_mac_flaguri(sv[1], type);
	}
	return r;
}
static inline int accept4(int s, struct sockaddr *a, socklen_t *l, int flags)
{
	int fd = accept(s, a, l);
	hds_mac_flaguri(fd, flags);
	return fd;
}
static inline int pipe2(int fd[2], int flags)
{
	if (pipe(fd))
		return -1;
	for (int i = 0; i < 2; i++) {
		if (flags & O_CLOEXEC)
			fcntl(fd[i], F_SETFD, FD_CLOEXEC);
		if (flags & O_NONBLOCK)
			fcntl(fd[i], F_SETFL, fcntl(fd[i], F_GETFL) | O_NONBLOCK);
	}
	return 0;
}
static inline int posix_fadvise(int fd, off_t off, off_t len, int advice)
{
	(void)fd; (void)off; (void)len; (void)advice;
	return 0; /* numai un sfat pentru cache */
}
/* firul principal (Cocoa cere fereastra si evenimentele pe el): hdsmac_fir.cpp */
void hdsMacPeFirulPrincipal(void (*f)(void *), void *arg, int asteapta);
int hdsMacEFirulPrincipal(void);
#ifdef __cplusplus
}
#endif
#define socket(d, t, p) hds_mac_socket(d, t, p)
#define socketpair(d, t, p, v) hds_mac_socketpair(d, t, p, v)

/* pthread_setname_np(fir, nume) din glibc; pe Darwin se poate numi numai firul curent */
#define pthread_setname_np(t, n) hds_mac_pthread_setname(t, n)
#ifdef __cplusplus
extern "C"
#endif
int hds_mac_pthread_setname(pthread_t t, const char *n);

#endif /* __APPLE__ */
#endif
