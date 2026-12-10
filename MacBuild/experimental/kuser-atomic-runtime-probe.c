/* Diagnostic only: exercise the separately built GCC ARM kuser helpers. */
#include <pthread.h>
#include <stdint.h>
#include <stdio.h>

extern int atomic_add4(int *, int) __asm__("__sync_fetch_and_add_4");
extern long long atomic_add8(long long *, long long) __asm__("__sync_fetch_and_add_8");
extern long long atomic_cas8(long long *, long long, long long) __asm__("__sync_val_compare_and_swap_8");
extern void atomic_barrier(void) __asm__("__sync_synchronize");

enum { THREADS = 4, ITERATIONS = 20000 };
static int count4;
static long long count8;

static void *worker(void *unused) {
    (void)unused;
    for (int i = 0; i < ITERATIONS; ++i) {
        atomic_add4(&count4, 1);
        atomic_add8(&count8, 1);
    }
    return NULL;
}

int main(void) {
    pthread_t threads[THREADS];
    for (int i = 0; i < THREADS; ++i) {
        if (pthread_create(&threads[i], NULL, worker, NULL)) return 2;
    }
    for (int i = 0; i < THREADS; ++i) {
        if (pthread_join(threads[i], NULL)) return 2;
    }
    atomic_barrier();
    long long expected = THREADS * ITERATIONS;
    long long old = atomic_cas8(&count8, expected, expected + 1);
    printf("count4=%d expected=%lld cas_return=%lld count8_after_cas=%lld\n",
           count4, expected, old, count8);
    return count4 != expected || old != expected || count8 != expected + 1;
}
