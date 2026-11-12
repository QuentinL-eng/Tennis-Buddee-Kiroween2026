/* Canary for requirement F-4: signed overflow MUST abort under UBSan (-fno-sanitize-recover).
 * Registered in CTest with WILL_FAIL. */
#include <limits.h>

int main(int argc, char **argv)
{
    (void)argv;
    volatile int x = INT_MAX;
    x = x + argc; /* argc >= 1, so this overflows */
    return x == 0;
}
