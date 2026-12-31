#include <omp.h>

int parallel_sum(void) {
    int result = 0;
#pragma omp parallel for reduction(+ : result)
    for (int i = 1; i <= 4; ++i)
        result += i;
    return omp_get_max_threads() > 0 ? result : -1;
}
