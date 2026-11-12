/* ADR 0004 bench experiment; see bench_gyro_fs.c. */
#ifndef BENCH_GYRO_FS_H
#define BENCH_GYRO_FS_H

#include "lsm6dsv320x.h"

void bench_gyro_fs_run(lsm_t *imu, int rounds);

#endif /* BENCH_GYRO_FS_H */
