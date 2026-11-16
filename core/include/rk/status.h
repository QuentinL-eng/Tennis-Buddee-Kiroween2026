/* Status codes returned by core functions. 0 is success; errors are negative. */
#ifndef RK_STATUS_H
#define RK_STATUS_H

typedef enum {
    RK_OK = 0,
    RK_ERR_ARG = -1,        /* a pointer was NULL or a size was wrong */
    RK_ERR_RANGE_CODE = -2, /* a sensor full-scale code core does not accept */
    RK_ERR_NOT_ROTATION = -3, /* a matrix is not orthonormal with det +1 */
    RK_ERR_DT = -4,           /* a time step was zero, negative or not finite */
    RK_ERR_NOT_READY = -5,    /* more samples are needed first */
    RK_ERR_TOO_OLD = -6,      /* the requested samples were already overwritten */
    RK_ERR_NO_DATA = -7,      /* samples the analysis needs are missing (a gap): no result is better than a guess */
    RK_ORIENT_RESTARTED = 1   /* not an error: the orientation filter (re)started from gravity */
} rk_status_t;

#endif /* RK_STATUS_H */
