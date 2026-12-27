---
name: lean
description: Formalize puzzles and mathematical claims in Lean 4, develop proofs, check counterexamples, and diagnose Lean or Lake toolchain mismatches. Use for Lean artifacts and proof review. An informal explanation alone does not need a project.
---

# Check the statement before proving it

Write down the intended domain, quantifier order, boundary cases, and exact claim. For a puzzle, separate existence, uniqueness, and optimality. Test a tiny instance by hand. Check for empty domains, contradictory premises, accidental natural-number truncation, or a conclusion already hidden in an assumption. Preserve supplied theorem signatures and definitions. Flag a false or ambiguous statement before changing it.

## Match the project

Read `lean-toolchain`, the Lake configuration, and the manifest if present. Check installed toolchains with `elan toolchain list` before invoking a proxy that might download one. In a trusted project with dependencies ready, compare `lake env lean --version` with the pin. If an import is missing, check the workspace, package revision, and built target before changing dependencies. Report missing prerequisites and avoid silent upgrades. Lake may execute project configuration and write build state.

## Develop and verify

Inspect local definitions and existing lemmas with the language server, `#check`, and `#print`. Use small examples to disprove bad conjectures or clarify an induction invariant. Distinguish an evaluated example from a proof of the whole statement.

For example, this puzzle asks whether a row can have 22 tiles in groups of three with one left over.

```lean
theorem tileCount : ∃ n : Nat, 3 * n + 1 = 22 := by
  exact ⟨7, rfl⟩
#print axioms tileCount
```

The witness settles existence. A request for uniqueness requires a stronger statement and a separate argument.

Run `lake env lean Puzzle.lean` for the changed file and the project's appropriate build or test target for dependents. Review warnings and inspect `#print axioms` for each promised result. Account for custom axioms, placeholders including `sorryAx`, and trusted computation mechanisms. Never hide a gap by weakening the theorem or adding assumptions. State which declaration, toolchain, checks, and trust assumptions were verified. A formal certification request also needs the project's full independent review procedure.

References include the [Lake manual](https://lean-lang.org/doc/reference/latest/Build-Tools-and-Distribution/Lake/) and [Lean's axiom guide](https://lean-lang.org/doc/reference/latest/Axioms/).
