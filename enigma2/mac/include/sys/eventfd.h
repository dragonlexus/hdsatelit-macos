/* HD Satelit pentru macOS (MAC1312A): eventfd() nu exista pe Darwin; hdsmac.cpp il face dintr-un socket UDP pe 127.0.0.1
 * legat la el insusi (ce se scrie pe el devine citibil pe acelasi descriptor, ca la eventfd). Scris de noi. */
#ifndef HDS_MAC_EVENTFD_H
#define HDS_MAC_EVENTFD_H
#include <stdint.h>
#define EFD_SEMAPHORE 1
#define EFD_CLOEXEC 02000000
#define EFD_NONBLOCK 04000
typedef uint64_t eventfd_t;
#ifdef __cplusplus
extern "C" {
#endif
int eventfd(unsigned int initval, int flags);
#ifdef __cplusplus
}
#endif
#endif
