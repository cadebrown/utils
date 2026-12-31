---
name: language-tooling
description: Build or debug a compiler front end, parser, Tree-sitter grammar, syntax tooling or language-server selection. Use compiler-development for LLVM code generation and mlir for dialect transformations.
---

# Keep the language contract and tools aligned

Record the language version, project root, source encoding, parser or compiler revision, generated artifacts and exact editor or client. Reduce a disagreement to one valid program, one invalid neighbor and an edit sequence. Preserve the project's generator and lockfile. Treat generated code as output unless the project explicitly owns it.

1. **Parsing.** Decide on precedence, associativity, ambiguity, trivia and error recovery. In a new Rust prototype consider Chumsky for parsing and Ariadne for diagnostics. Keep source spans through lowering. Test a non-ASCII character before an error and map byte offsets to the coordinate convention expected by the renderer or client.
2. **Grammar.** For a trusted Tree-sitter project check the installed CLI first. In a disposable copy use the project's generation command, `tree-sitter test` and `tree-sitter parse sample.ext`. Compare node shapes and missing nodes. Test incremental edits against a clean parse of the final source.
3. **Editor.** Identify who launches each language server. Compare executable, arguments, workspace root, environment and project version in a terminal and editor. Test initialization, one diagnostic, a valid neighbor and completion or navigation. Check that saving clears the stale error. Keep one primary diagnostic provider per task.
4. **Version selection.** Inspect the local manifest and binaries before accepting a global compiler. For Zig, compare the actual compiler and ZLS compatibility. For TypeScript check the project's version, initialized SDK and supported language protocol. For C++ compare compile commands and headers with the actual build.

For `a-b-c` check the intended tree rather than only its final value. If a parser generator or server is unavailable, keep a minimal fixture and separate an unverified integration from a direct compilation result.
