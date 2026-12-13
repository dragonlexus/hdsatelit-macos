/* HD Satelit pentru macOS (MAC1312A, 13.12.2026): functiile Linux/glibc pe care enigma2 le foloseste si Darwin nu le are.
 * Se compileaza cu -include hdsmac.h, ca restul; aici apelurile Darwin adevarate (socket, socketpair) fara macrouri. Scris de noi. */
#include <sys/types.h>
#include <sys/socket.h>
#include <netinet/in.h>
#include <arpa/inet.h>
#include <fcntl.h>
#include <unistd.h>
#include <errno.h>
#include <pthread.h>
#include <string.h>
#include <stdio.h>
#include <stdlib.h>
#include <sys/eventfd.h>
#include <sys/inotify.h>
#undef socket
#undef socketpair
#undef pthread_setname_np

static void hds_flaguri(int fd, int type)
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

extern "C" int hds_mac_socket(int domain, int type, int protocol)
{
	int fd = socket(domain, type & ~(SOCK_CLOEXEC | SOCK_NONBLOCK), protocol);
	hds_flaguri(fd, type);
	return fd;
}

extern "C" int hds_mac_socketpair(int domain, int type, int protocol, int sv[2])
{
	int r = socketpair(domain, type & ~(SOCK_CLOEXEC | SOCK_NONBLOCK), protocol, sv);
	if (r == 0) {
		hds_flaguri(sv[0], type);
		hds_flaguri(sv[1], type);
	}
	return r;
}

extern "C" int accept4(int s, struct sockaddr *a, socklen_t *l, int flags)
{
	int fd = accept(s, a, l);
	hds_flaguri(fd, flags);
	return fd;
}

extern "C" int pipe2(int fd[2], int flags)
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

extern "C" int posix_fadvise(int fd, off_t off, off_t len, int advice)
{
	(void)fd; (void)off; (void)len; (void)advice;
	return 0; /* numai un sfat pentru cache; pe Darwin nu e nevoie */
}

/* eventfd: socket UDP pe 127.0.0.1 legat si conectat la el insusi; write() pune o datagrama in propria coada (citibil),
 * read() o scoate. Ajunge pentru folosirea din enigma2 (trezirea unui fir care asteapta in poll()). */
extern "C" int eventfd(unsigned int initval, int flags)
{
	int fd = socket(AF_INET, SOCK_DGRAM, 0);
	if (fd < 0)
		return -1;
	struct sockaddr_in a;
	memset(&a, 0, sizeof(a));
	a.sin_family = AF_INET;
	a.sin_addr.s_addr = htonl(INADDR_LOOPBACK);
	a.sin_port = 0;
	socklen_t l = sizeof(a);
	if (bind(fd, (struct sockaddr *)&a, sizeof(a)) || getsockname(fd, (struct sockaddr *)&a, &l) ||
	    connect(fd, (struct sockaddr *)&a, sizeof(a))) {
		int e = errno;
		close(fd);
		errno = e;
		return -1;
	}
	if (flags & EFD_CLOEXEC)
		fcntl(fd, F_SETFD, FD_CLOEXEC);
	if (flags & EFD_NONBLOCK)
		fcntl(fd, F_SETFL, fcntl(fd, F_GETFL) | O_NONBLOCK);
	if (initval) {
		uint64_t v = initval;
		if (send(fd, &v, sizeof(v), 0) < 0) { /* nimic: valoarea initiala e numai un semn */ }
	}
	return fd;
}

/* memfd_create (dvbfals: /proc/bus/nim_sockets in memorie): fisier temporar sters imediat dupa deschidere */
extern "C" int hds_mac_memfd(const char *nume, unsigned fl)
{
	(void)nume;
	const char *t = getenv("TMPDIR");
	char c[1024];
	snprintf(c, sizeof(c), "%s/hds-memfd-XXXXXX", t && *t ? t : "/tmp");
	int fd = mkstemp(c);
	if (fd >= 0) {
		unlink(c);
		if (fl & 1)
			fcntl(fd, F_SETFD, FD_CLOEXEC);
	}
	return fd;
}

extern "C" int inotify_init(void) { errno = ENOSYS; return -1; }
extern "C" int inotify_init1(int) { errno = ENOSYS; return -1; }
extern "C" int inotify_add_watch(int, const char *, uint32_t) { errno = ENOSYS; return -1; }
extern "C" int inotify_rm_watch(int, int) { errno = ENOSYS; return -1; }

extern "C" int hds_mac_pthread_setname(pthread_t t, const char *n)
{
	if (!pthread_equal(t, pthread_self()))
		return 0; /* Darwin numeste numai firul curent */
	char b[64];
	strncpy(b, n ? n : "", sizeof(b) - 1);
	b[sizeof(b) - 1] = 0;
	return pthread_setname_np(b);
}
