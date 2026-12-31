---
name: compiler-development
description: Develop LLVM passes, ORC JITs, target backends and code generation tests or diagnose compiler-driver mismatches. Use mlir for dialect-specific reductions and native-debug for application crashes.
---

# Follow a source change through the compiler

Identify the target triple, CPU features, ABI, source revision and build root. Compare the actual compiler, linker, clangd, formatter, tools, installed headers and libraries. Use `llvm-config --version`, `llvm-config --bindir` and `clang -print-resource-dir`. Honor the project's locked toolchain. A compiler invoked through a wrapper may supply its own include and link paths.

1. Reproduce the compile and link separately from a clean build directory. For an editor-only diagnostic, inspect a single compile database record and try `clangd --check=example.cpp --compile-commands-dir=build`. Only allow driver queries against exact, trusted compilers. Compare resource and SDK paths with the successful command.
2. Save a minimal input. Inspect unoptimized IR, optimized IR and target assembly using tools from one release. On a modern LLVM fixture run `opt -S -passes=instcombine example.ll -o result.ll`. For a target port, check registration, data layout and calling convention before instruction selection and emission. Compare object metadata and behavior with a known implementation.
3. Create a focused lit case. Use `FileCheck example.ll < result.ll` with a function label and stable semantic expectations. Show the check rejects a deliberately wrong result. A matching instruction does not prove equivalent execution. Add representative outputs and edge cases.
4. Run the project's focused target and its neighboring tests. If the backend or target hardware is unavailable, report the last stage verified, such as object generation. Keep unsupported execution or performance claims open.

For a language runtime using [ORC](https://llvm.org/docs/ORCv2.html), start with an LLJIT instance and one trusted, self-contained function. Use the JIT's data layout, verify the module and transfer its ownership with a compatible thread-safe context. Test insertion and symbol lookup separately. Check the calling convention and function type before comparing the result with an interpreter. A second lookup for a missing symbol should return a handled error. Never execute untrusted IR.

Use the checkout's coding standards and [LLVM testing guide](https://llvm.org/docs/TestingGuide.html). Check the project build before reaching for `llvm-howto`, `llvm-coding-standards` or `mlir-coding-standards`.
