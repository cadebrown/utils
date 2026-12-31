---
name: concurrency-debug
description: Reproduce and diagnose a race, deadlock, starvation or missed notification in project-owned concurrent code. Choose performance-tracing for routine latency measurement.
---

# Determine how progress stopped

Record the smallest input, thread count, last completed operation and a time bound. Use a disposable test instance. Debugger attachment and tracing can change scheduling. Avoid reading live private state. When only reports are available, identify their build, timestamps and thread identities.

1. Capture two or more thread snapshots far enough apart to cover normal work. In LLDB use `thread backtrace all`. In GDB use `thread apply all bt`. Ask which event each thread is waiting for, who can deliver it and what that owner currently holds.
2. Draw a thread → resource → owner graph. Distinguish a cycle from a missing producer, a task waiting for its own executor, or contention that eventually clears. Check callbacks, cancellation paths and shutdown. A single mutex wait does not establish deadlock.
3. For a suspected data race, use the project's ThreadSanitizer build on a supported target. For a small C++ fixture, compile and link with `-g -O1 -fsanitize=thread`. Record both access sites and their synchronization. A clean run only covers observed schedules. Where supported, use rr on a bounded synthetic reproducer for deterministic replay, with traces kept private.
4. Write a bounded regression using a barrier or explicit event sequence instead of a sleep. Confirm it detects the prior failure. Recheck normal execution, cancellation and shutdown under one worker and several workers.

For example, if a callback needs a mutex held by the caller waiting for that callback, move the wait outside the critical section and revalidate the protected state after reacquisition. If diagnosis depends on unavailable tracing, preserve the failing test and report the unresolved edge. [ThreadSanitizer guide](https://clang.llvm.org/docs/ThreadSanitizer.html).
