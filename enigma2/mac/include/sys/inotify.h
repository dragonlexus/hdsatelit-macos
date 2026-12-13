/* HD Satelit pentru macOS (MAC1312A): Darwin n-are inotify; functiile intorc -1/ENOSYS, iar codul care le foloseste
 * (rcinput: dispozitivele noi din /dev/input) merge mai departe fara ele (pe Mac tastatura si telecomanda vin prin SDL). */
#ifndef HDS_MAC_INOTIFY_H
#define HDS_MAC_INOTIFY_H
#include <stdint.h>
struct inotify_event { int wd; uint32_t mask, cookie, len; char name[]; };
#define IN_ACCESS 0x1
#define IN_MODIFY 0x2
#define IN_ATTRIB 0x4
#define IN_CLOSE_WRITE 0x8
#define IN_MOVED_FROM 0x40
#define IN_MOVED_TO 0x80
#define IN_CREATE 0x100
#define IN_DELETE 0x200
#define IN_NONBLOCK 04000
#define IN_CLOEXEC 02000000
#ifdef __cplusplus
extern "C" {
#endif
int inotify_init(void); int inotify_init1(int f); int inotify_add_watch(int fd, const char *p, uint32_t m); int inotify_rm_watch(int fd, int wd);
#ifdef __cplusplus
}
#endif
#endif
