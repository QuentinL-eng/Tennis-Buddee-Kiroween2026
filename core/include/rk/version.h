/* core library version. Bumped on any change to a public header or algorithm output. */
#ifndef RK_VERSION_H
#define RK_VERSION_H

#define RK_CORE_VERSION_MAJOR 0
#define RK_CORE_VERSION_MINOR 1
#define RK_CORE_VERSION_PATCH 0

/* Packed as (major << 16) | (minor << 8) | patch, so manifests can record one integer. */
unsigned long rk_core_version(void);

#endif /* RK_VERSION_H */
