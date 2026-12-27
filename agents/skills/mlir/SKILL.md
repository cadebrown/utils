---
name: mlir
description: Diagnose MLIR dialect, verifier, pass pipeline, and lowering problems. Use to reproduce an IR failure, reduce a test, or validate a transformation. For ordinary native crashes without MLIR, use a native debugger workflow.
---

# Isolate an MLIR transformation

Start with the project's compiler driver, original input, exact pass pipeline, expected result, and first divergent behavior. Record target, build type, source revision, flags, and plugins. Read the checkout's applicable instructions and check for relevant upstream skills in that revision. This is an independent workflow. The [MLIR source tree](https://github.com/llvm/llvm-project/tree/main/mlir) and [language reference](https://mlir.llvm.org/docs/LangRef/) are the authorities for upstream behavior. Downstream operations may have different contracts.

## Identify the failing boundary

1. Locate the matching build's `mlir-opt` and `mlir-reduce`. Check `--version`, `--help`, and the optimizer's `--show-dialects`. Compare the actual pass names, registration, nesting, and source revision. A missing dialect in a stock optimizer is a reason to use the project driver. Avoid bypassing registration or verification to make the input parse.
2. Parse and verify the input alone, then replay the original pipeline. For example, `mlir-opt sample.mlir --pass-pipeline='builtin.module(canonicalize)' --mlir-print-ir-before-all` shows the input to canonicalization. Save IR and diagnostics separately. Narrow the pipeline while preserving its nesting and prerequisites. Compare the last correct state with the first wrong state. A failure that disappears with threading disabled deserves a separate concurrency check.
3. For invalid IR, inspect the first violated invariant, including region terminators, dominance, types, and symbol scope. For wrong output, run the same input through a trusted baseline and compare values under the intended numerical rules. Verification alone cannot detect a legal transformation that changes the result.

## Reduce and retest

Keep an untouched original. Write a small, bounded tester for one symptom, such as an exact wrong result for a valid function. Exercise it on the original, a clean control, and an unrelated failure. In [MLIR's tester](https://github.com/llvm/llvm-project/blob/main/mlir/lib/Reducer/Tester.cpp), **nonzero means interesting**. Use 1 only for the matched symptom and 0 for other outcomes. Check dependencies first so a missing command cannot masquerade as a match.

With an executable tester in a scratch directory, run `mlir-reduce sample.mlir --reduction-tree="test=$PWD/interesting.sh" -o reduced.mlir`. Check local syntax first. If unavailable, remove unrelated functions or passes incrementally. Reparse and replay the reduced case independently. Preserve the original symptom and add a narrowly targeted regression check. Report the exact driver, revision, pipeline, and both outcomes.

Consult [debugging tips](https://mlir.llvm.org/getting_started/Debugging/), [reduction](https://mlir.llvm.org/docs/Tools/mlir-reduce/), and [testing](https://mlir.llvm.org/getting_started/TestingGuide/).
