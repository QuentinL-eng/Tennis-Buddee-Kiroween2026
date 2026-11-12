#include "rk/version.h"

unsigned long rk_core_version(void)
{
    return ((unsigned long)RK_CORE_VERSION_MAJOR << 16) |
           ((unsigned long)RK_CORE_VERSION_MINOR << 8) |
           (unsigned long)RK_CORE_VERSION_PATCH;
}
