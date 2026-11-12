/* Canary for requirement F-4: this program has a heap overflow and MUST fail under ASan.
 * Registered in CTest with WILL_FAIL. Test-only: core/src never uses the heap. */
#include <stdlib.h>

int main(void)
{
    volatile char *p = malloc(4);
    p[4] = 1; /* one past the end */
    free((void *)p);
    return 0;
}
