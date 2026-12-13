/* HD Satelit pentru macOS (MAC1312A): bswap_* din glibc */
#ifndef HDS_MAC_BYTESWAP_H
#define HDS_MAC_BYTESWAP_H
#include <libkern/OSByteOrder.h>
#define bswap_16(x) OSSwapInt16(x)
#define bswap_32(x) OSSwapInt32(x)
#define bswap_64(x) OSSwapInt64(x)
#endif
