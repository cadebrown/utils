---
name: binary-inspection
description: Inspect the build products of an owned project for architecture, ABI, missing symbols, linking and debug metadata without executing them. Use native-debug for live failures.
---

# Compare the artifact that ran with the artifact that was built

Start with a known build, target and failing observation. Preserve the original. Use the project's selected LLVM suite and an explicit target slice for universal binaries. Inspect only relevant metadata. Paths and symbol names may disclose project information.

1. Identify the format with `file sample.o`. Run `llvm-readobj --file-headers --sections sample.o` and `llvm-nm --defined-only sample.o`. Compare architecture, section sizes and expected exports to a known working build.
2. For a missing C++ symbol, compare the caller's unresolved name to each provider's raw name before demangling. Check language linkage, visibility, archive member selection and target ABI. Inspect ELF dependencies and loader search paths via `llvm-readelf -d` or Mach-O dependencies via `otool -L`. Leave unknown artifacts unexecuted.
3. Verify symbols against the executable's build ID or Mach-O UUID. Use `llvm-dwarfdump --verify` on the matching object or symbols. For source mapping, compare a known function in debug and optimized builds. Inlining and stripping affect what can be recovered.

A minimal fixture is `int twice(int x) { return x + x; }` in a fresh `sample.c`. Build with `clang -g -c sample.c -o sample.o` and check for `twice` or the platform's prefixed spelling. A name match alone cannot prove the calling convention or runtime binding. If the target slice, symbols or compiler are missing, list what remains unknown. See the [LLVM command guide](https://llvm.org/docs/CommandGuide/).
