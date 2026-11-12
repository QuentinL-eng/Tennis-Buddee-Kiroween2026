/* Canary for requirement F-3: this file has an unused variable and MUST fail to compile
 * with the project warning flags. Registered in CTest with WILL_FAIL. */
int canary(void)
{
    int unused = 0;
    return 1;
}
