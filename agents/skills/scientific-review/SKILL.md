---
name: scientific-review
description: Audit a scientific claim, review a manuscript or assess a completed formal proof against its evidence and assumptions. Use for reproducibility checks and final certification. Routine Lean proof development belongs in lean.
---

# Match the verdict to the evidence

Write the claim in a form that can fail. Identify the population or mathematical domain, comparison, outcome and scope. Determine whether the user needs source review, a rerun, independent replication or formal certification. Keep private manuscripts, reviewer identities and unpublished material within their authorized audience.

## Review an empirical result

Locate the actual paper version, correction record, relevant table or derivation, and the data and code release used. Record a stable identifier and location for each decisive result. Trace related publications to their underlying samples. Check exclusions, missing observations, uncertainty and whether the reported metric addresses the stated question. Read the strongest contrary result under the same criteria.

For a rerun, specify the target quantity and tolerance before comparing outputs. Preserve the input revision, environment, seed, command, output and any deviations. Distinguish reanalysis of the same data from a test with independently collected data. A metadata entry, inaccessible appendix or author response cannot substitute for the missing observation.

For example, 80 successes in 100 attempts may come from 10 participants with 10 attempts each. The observed attempt rate is 80%. Estimating how many people succeed at least once requires the per-person outcomes. Identify exactly which missing data would settle that question.

## Review a finished Lean result

Compare the full declaration and imported definitions with the intended theorem. Check quantifier order, domains, boundary cases, satisfiable hypotheses and any weakened conclusion. In a trusted project, build the delivered revision with the pinned toolchain and relevant targets. Inspect proof dependencies for holes and use `#print axioms` on each claimed result. Account for every extra assumption, including a hidden placeholder or trusted evaluation step.

Follow the project's prescribed checker and acceptance criteria. For a toolchain providing [Lean's built-in replay checker](https://github.com/leanprover/lean4/blob/v4.33.1/src/LeanChecker.lean), `lake env leanchecker --fresh Example` replays one built module and its imports in a fresh environment. Substitute the actual module name. This uses Lean's own kernel. A project requiring a separate checker or independent implementation still needs that step.

A declaration can replay successfully while relying on an axiom asserting its conclusion. Review [axiom dependencies](https://lean-lang.org/doc/reference/latest/Axioms/) separately. Preserve the exact statement, revision, toolchain, build, axiom report and checker result. If a required step is absent or fails, withhold certification and state the strongest completed check. Recheck affected results after a change.

For each disputed claim give the evidence, the inference it permits and the smallest correction or experiment that would resolve the gap. Keep computational examples distinct from a proof of a universal claim.
