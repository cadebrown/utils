---
name: performance-tracing
description: Profile a local workload or investigate CPU, memory, I/O and child process growth. Use for performance regressions or surviving helpers. Use concurrency-debug for suspected deadlocks.
---

# Attribute the resource cost before tuning

Pick a representative workload with an outcome check. Record its version, inputs, thread count, sample duration, cache state and hardware. Run the baseline several times outside the profiler. Keep system inspection narrow. Raw process arguments, environment variables and captures can expose private data.

| Question | First observation | Follow-up |
| --- | --- | --- |
| Which process grew? | Compare PID, parent, start time, elapsed time, CPU and resident memory at idle, during work and after exit. | Confirm ownership before attributing helpers. Shared mappings make summed RSS a poor estimate of exclusive memory. |
| Where did CPU time go? | Use Instruments Time Profiler or macprof on macOS. For a Linux fixture use `perf stat -- ./fixture` when available. | Compare inclusive and self time, then inspect one hot path with symbols from the same build. |
| Why did elapsed time increase? | Compare CPU time with wall time, page faults, I/O and scheduler waits. | Use a short workload-scoped file or scheduler trace only if needed and authorized. |
| Is memory retained? | Measure after repeated identical batches followed by a quiet period. | Separate allocator reuse, mapped files, increasing live allocations and orphaned service processes. |

For a helper leak, compare one worker with several workers using the same input, record per-worker creation and exit, and repeat after a normal shutdown. A long-lived shared daemon may be intentional. Do not kill a process or change tracing permissions as a diagnostic shortcut.

Repeat the uninstrumented workload after one change. Report median and variation, correctness, peak resource use, and the largest unresolved source of error. If profiling is unavailable, give the timing and process evidence separately.
