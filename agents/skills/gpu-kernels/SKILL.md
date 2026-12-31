---
name: gpu-kernels
description: Develop or measure CUDA, Triton, cuTile or Metal kernels and diagnose device-specific numerical or performance differences. Skip GPU tuning for ordinary CPU-only work.
---

# Check the computation before measuring speed

Use only a designated test device and a bounded workload. Identify GPU, driver, compiler, selected runtime, layout, stream ownership, precision, shape, launch dimensions and expected memory use. Probe existing capabilities before installing anything. Keep CPU and GPU baselines separate. A CPU fallback cannot certify a GPU result.

1. Start with a small reference implementation and declared tolerances for each dtype. Compare shapes, finite values, absolute and relative error and the worst index. Check a non-multiple of tile width, a boundary shape, strides and a deliberately different output. Reject a benchmark if the workload silently skips the tail.
2. For CUDA Python streams and launches use `cuda-python`. For conversion use `tilegym-converting-cutile-to-triton`. For a suspected CUDA indexing or synchronization error consult `compute-sanitizer-diagnose-cuda-bugs`. For a port of an application use `nsight-port-cpu-to-gpu`. Check whether the required binaries and GPU exist. Apple Metal uses its own profiler and runtime.
3. Separate first compilation, warmup, host-to-device transfer, steady-state execution and synchronization. Time completed work with device events or an explicit synchronization boundary. Keep equivalent work and repeat counts. Record median and dispersion, memory, clocks and concurrent activity.
4. Compare the timeline before profiling individual kernels. Distinguish synchronization waits, host overhead and transfer costs. Only tune the demonstrated bottleneck. Re-run correctness after each candidate and record scope of any improvement.

For multi-GPU tasks, verify each local result before testing transfers or a bounded collective. Use `nccl-docs` for a version-specific collective API. A healthy single-device test says nothing about peer communication. See [Triton tutorials](https://triton-lang.org/main/getting-started/tutorials/index.html) and [CUDA documentation](https://docs.nvidia.com/cuda/).
