---
name: second-opinion
description: Give an independent assessment of a decision, proposal, or analysis, then compare it with the existing recommendation. Use when the user wants another judgment or competing explanations. For a fixed pass/fail contract, perform the requested validation directly.
---

# Form a judgment before comparing conclusions

Identify the decision, the user's priorities, hard constraints, and what evidence could change the answer. Distinguish two tasks.

- **Assessment** asks which option is preferable or which explanation is most credible. Choose and justify the criteria, then apply the same criteria to plausible alternatives.
- **Validation** asks whether a defined claim or artifact meets a stated requirement. Preserve the requirement, execute the relevant check when authorized, and report observed results and omissions. A favorable opinion cannot substitute for that check.

If both are requested, keep the results distinct. A design can pass its tests and still be the wrong choice.

## Reduce anchoring

Start from primary evidence, raw measurements, or a small worked example before reading the previous rationale when possible. If the earlier answer is already visible, disclose that limitation when independence matters. Reconstruct the reasoning another way. A second reading of the same analysis provides less assurance than an independent calculation.

If an independent reviewer is authorized and useful, supply the question, original constraints, and evidence without the preferred answer. Limit access to what the reviewer needs. Never send material to an external service or solicit someone else's opinion without authorization. Identify whether an independent reviewer actually participated.

## Resolve the difference

Write down a provisional recommendation, its strongest objection, and the condition that would reverse it. Compare with the first assessment. Trace disagreement to evidence, assumptions, or priorities. For a factual conflict, identify or run the smallest discriminating check. If evidence is insufficient, give a conditional decision and name the missing observation. Avoid inventing disagreement for balance.

For example, both storage plans may satisfy a 30-minute backup window. If the priority is recovery, compare measured restore times and the consequences of losing a key. A successful backup alone leaves the restore question open.

For empirical claims, see the [National Academies' discussion of reproducibility](https://www.nationalacademies.org/read/25303/chapter/5).

## Review code

For an independent code review, follow an input through callers, the changed branch, downstream consumers and tests. Compare the original failing case with ordinary use. Examine state transitions, load, failure handling and recovery. Identify unnecessary complexity only when a simpler path satisfies the same constraints. Report actionable findings with the triggering input, consequence, exact location and a focused check. Separate verified failures from assumptions and remaining risks.
