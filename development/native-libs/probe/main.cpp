#define CL_TARGET_OPENCL_VERSION 300
#define GLFW_INCLUDE_NONE
#include <CL/cl.h>
#include <GLFW/glfw3.h>
#include <fftw3.h>
#include <omp.h>
#include <pango/pangocairo.h>
#include <vulkan/vulkan.h>
#ifdef __APPLE__
#include <MoltenVK/mvk_vulkan.h>
#endif
#include <cstdio>

extern "C" int parallel_sum(void);

int main() {
    static_assert(sizeof(cl_uint) == 4 && VK_HEADER_VERSION > 0);
    if (parallel_sum() != 10 || omp_get_max_threads() < 1)
        return 1;
    // No graphics context, window, device enumeration or external resources.
    int major, minor, patch;
    glfwGetVersion(&major, &minor, &patch);
    double samples[] = {1, 2, 3, 4};
    fftw_complex spectrum[3];
    auto plan = fftw_plan_dft_r2c_1d(4, samples, spectrum, FFTW_ESTIMATE);
    if (!plan)
        return 2;
    fftw_execute(plan);
    fftw_destroy_plan(plan);
    if (spectrum[0][0] != 10.0 || major < 3)
        return 3;
    std::printf("OpenMP sum 10, FFT DC 10, GLFW %d.%d.%d, Cairo %s, Pango %s\n",
                major, minor, patch, cairo_version_string(), pango_version_string());
}
