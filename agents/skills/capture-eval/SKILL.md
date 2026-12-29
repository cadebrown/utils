---
name: capture-eval
description: Convert a reported agent mistake, correction or set of examples into an offline regression case and validate its grader. Use for evaluation design and failure analysis. Ordinary bug fixes alone do not require a saved agent case.
---

# Make the grader distinguish two plausible answers

Use the examples or requirements in scope. Establish the information the solver had, what it did and which observation or explicit requirement establishes the error. Separate missing tools, ambiguous requests and infrastructure failures from an incorrect decision. In a collection, group retries and variants of the same incident before counting. Keep related variants on the same side of any evaluation split. Report how examples were selected and the number examined.

## Build a fresh case

Remove identifying details and supply a small invented instance that still triggers the decision. Keep the solver prompt separate from the answer, rubric and later evidence. Avoid clues in the case ID or file names. Keep uncertain interpretations as reviewer questions. Save only in an approved location, or return the case in the reply when the task is read-only. Do not collect other sessions or launch a model as part of case preparation.

For a structured answer, check only fields whose values follow uniquely. Write an acceptable answer, then alter one property at a time. Each altered answer must fail exactly the intended check. Try another valid answer with different wording. If it fails, narrow the check or move that requirement into human review. For code, exercise the resulting behavior in an isolated project fixture when in scope.

Example — A solver must report a catalog code supplied as the string `"007"`. Reject the integer `7` and accept an alternative explanation that preserves the string. Check the exact field value automatically. A reviewer can decide whether the explanation accurately describes why leading zeros matter.

## Exercise the controls offline

If the optional setup CLI supports agent evaluations, use its local JSON format. This synthetic `case.json` targets one property.

```json
{
  "id": "catalog-field",
  "prompt": "Read code 007. Return the verbatim code as the code field in JSON.",
  "rubric": "Any explanation must preserve the meaning of leading zeros.",
  "checks": [{"field": "code", "equals": "007"}],
  "positive": {"code": "007"},
  "negatives": [{"code": 7}]
}
```

Run the checks with each control saved in turn as a separate `answer.json`. For a case with multiple fields, see `agents/evals/example.json` in the utilities checkout.

```sh
setup agents eval view case.json
setup agents eval rubric case.json
setup agents eval check case.json answer.json
```

Inspect the solver view for accidental hints. Keep the case and rubric out of the solver's workspace. A failed check on a valid answer file differs from an invalid case or missing tool. Without the CLI, compare each answer against the same criteria by hand and label that result. Report the case, controls tested, uncovered requirements and any observed solver results separately. Passing controls only tests the grader.
