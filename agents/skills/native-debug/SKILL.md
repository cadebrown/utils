---
name: native-debug
description: Diagnose crashes, hangs, and performance regressions in the user's own native programs. Use matching symbols, debugger traces, disassembly, or profiling to explain observed behavior. Excludes vulnerability discovery, exploitation, and third-party target analysis.
---

# Explain a native failure or slowdown

Establish the executable, input, expected behavior, platform, architecture, build flags, revision, and failure frequency. Prefer existing reports and artifacts. Reproduce only in an authorized environment with disposable input. Attaching can pause a live process. Keep crash dumps and traces private and extract only the necessary frames.

## Crash or hang

Match the executable and debug symbols by build ID or UUID. Account for relocated addresses and inlining. A matching filename is insufficient. If symbols are missing, retain module offsets and request or locate matching artifacts before claiming a source line.

With a stopped LLDB target, inspect `thread backtrace all`, select the relevant thread and frame, then use `frame info`, `frame variable`, and `disassemble --frame --mixed` as needed. Read the instruction at the reported PC in the correct image and compare it with nearby source and the relevant operands. For offline inspection, `disassemble --name twice --mixed` can show how a known function was compiled. Avoid evaluating expressions that call application code.

Trace the observed failure back to the first broken program invariant. A final assertion may only report an earlier invalid state. For a hang, compare stacks from separate observations and identify which thread could make progress. A single waiting frame rarely identifies the cause.

In a trusted GDB session on a project fixture, start with `info threads`, `thread apply all bt`, then select the relevant thread and frame before `info line` and `info locals`. Inspect only the values necessary to explain the failure. Preserve the original optimization level for the first reproduction. For an extra diagnostic build, add debug information to the target and its dependencies, retain frame pointers when appropriate and keep the matching symbols. Confirm a breakpoint maps to the expected line and artifact. Do not treat failure to reproduce at a different optimization level as a fix.

Use `binary-inspection` for an ABI or symbol mismatch, `concurrency-debug` for progress and synchronization, and `performance-tracing` for process and resource costs. When debugger access is unavailable, report the failed prerequisite and continue with existing reports and offline symbols.

## Slowdown

Define one metric and a repeatable workload. Keep optimization, warmup, input, and hardware comparable. Measure a baseline before instrumenting. Use a sampling profiler such as Instruments Time Profiler for active CPU time. Investigate scheduler or I/O waits separately when wall time grows without extra CPU time. Compare self time with inclusive time and inspect hot callers before changing code.

For example, a slow image export with most samples under a wrapper warrants inspection of the nested encoder. Sample counts alone do not establish call frequency. Recheck output correctness and the same metric after a change. Report the evidence, the inference, and any uncertainty from sampling, missing symbols, or changed builds.

See the [LLDB command map](https://lldb.llvm.org/use/map.html) and [Apple's Instruments tutorial](https://developer.apple.com/tutorials/instruments/determining-execution-frequency).
