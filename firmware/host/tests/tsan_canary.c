/* Canary: a deliberate data race that MUST fail under ThreadSanitizer, proving the threaded tests really run
 * instrumented. Registered with WILL_FAIL. */
#include <pthread.h>

static int shared;

static void *writer(void *arg)
{
    (void)arg;
    for (int i = 0; i < 100000; i++) shared++;
    return NULL;
}

int main(void)
{
    pthread_t a, b;
    pthread_create(&a, NULL, writer, NULL);
    pthread_create(&b, NULL, writer, NULL);
    pthread_join(a, NULL);
    pthread_join(b, NULL);
    return shared == 0;
}
