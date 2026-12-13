/* HD Satelit pentru macOS (MAC1312A): prctl() nu exista; PR_SET_PDEATHSIG si PR_SET_NAME nu fac nimic aici */
#ifndef HDS_MAC_PRCTL_H
#define HDS_MAC_PRCTL_H
#define PR_SET_PDEATHSIG 1
#define PR_SET_NAME 15
static inline int prctl(int o, ...) { (void)o; return 0; }
#endif
