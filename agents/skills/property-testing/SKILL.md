---
name: property-testing
description: Find general invariants and build repeatable generative tests for project code, including stateful sequences, data formats and numerical tolerances. Use for correctness testing with bounded fixtures.
---

# Turn a failure into a property

State the contract and one counterexample from the project's own input domain. Pick the smallest observable property distinguishing correct and incorrect behavior. A paired writer and reader can share a bug. Include an independent reference or a known input/output pair where possible.

- Prefer the project's existing framework, such as proptest for Rust, Hypothesis for Python or fast-check for TypeScript. If none is available, exercise a small deterministic enumeration before adding a dependency.
- Build valid inputs by construction. Include empty, singleton, duplicate, Unicode and boundary cases where meaningful. Bound length, recursion, run count and time. For state machines generate operations and expected transitions against a small model.
- Check individual invariants. A sorting result should be ordered and preserve the multiplicity of every value. A sorted set falsely passes an ordering-only test on `[2, 1, 2]`. A normalizer can be idempotent yet erase the whole input. Keep the independent expected value.
- Demonstrate that a deliberately wrong implementation in a disposable test fails. Shrink the example, record the seed, version and minimal fixture, and turn the small case into an ordinary regression test. Keep the generator for future variation.

Run the smallest test first, then the normal locked suite. For Rust use the project’s nextest workflow when available and run doctests separately. Keep randomized performance measurements out of deterministic correctness gates. Report skipped cases and cases filtered out by a generator.
