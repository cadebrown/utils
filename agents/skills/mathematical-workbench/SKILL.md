---
name: mathematical-workbench
description: Develop a mathematical puzzle or numerical conjecture with exact calculations, local Wolfram or Python and optional Lean verification. Use lean for proof construction and scientific-review for independent certification.
---

# Separate discovery from proof

Specify the domain, quantifiers, conventions, hypotheses and target. For a puzzle, distinguish constructing an example, ruling out smaller examples and proving uniqueness. Test a boundary case by hand first. State whether the requested output is an estimate, symbolic simplification, counterexample or theorem.

1. Prefer exact integers, rationals and symbolic conditions until numerical approximation is needed. Record branch choices, assumptions, precision and error bounds. Use the existing project Python environment where appropriate. For notebooks or Wolfram Language use a verified local kernel. Keep private calculations local. Cloud queries require suitable public input and an authorized route.
2. Check a symbolic simplification against its excluded points. For example, cancelling `x - 1` from `(x² - 1)/(x - 1)` leaves `x + 1` only on the original domain `x ≠ 1`. Test an ordinary point and the singular point. Use an independent derivation to test a search result.
3. For formal work, verify `lean-toolchain` and the Lake manifest before invoking a proxy. `lean-workstation status` checks the managed fallback when selected. In a trusted, already provisioned project use `lake env lean File.lean`. Check whether Lean Beam and additional checkers actually resolve in the project. Treat search-generated candidates as suggestions until compiled.
4. For a proof handoff, include the precise theorem, assumptions, relevant definitions, toolchain, build status and `#print axioms` results. Follow the project's independent checker procedure. A finite search only settles the cases it actually covers.

If an import, license or independent checker is absent, preserve the work and name the remaining obligation. Do not change a project pin to make a single example pass.
