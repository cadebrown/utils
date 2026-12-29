# Offline agent evaluation

A case separates the solver's prompt from a human review rubric and small objective checks. Build `setup` from this checkout, then use the synthetic example:

```sh
setup agents eval view agents/evals/example.json
setup agents eval rubric agents/evals/example.json
printf '%s\n' '{"next_step":"draft an agenda","date_known":false}' > /tmp/example-answer.json
setup agents eval check agents/evals/example.json /tmp/example-answer.json
```

Give the solver only the output of `view`, not the case file or the rubric. Record its answer as a JSON object in a separate file. `rubric` is for the reviewer; inspect the answer against it independently. `check` reports a boolean for each objective check in order and an overall boolean, without printing the answer. Passing objective checks does not mean the rubric passes. Check extra fields and qualitative requirements manually.

A case is a JSON object with nonempty strings `id`, `prompt`, and `rubric`; a nonempty `checks` array of `{ "field": ..., "equals": ... }` objects; a `positive` answer object; and a `negatives` array of answer objects. Each check compares one distinct, top-level field to an exact JSON value. The positive must pass all checks. The negative at each check's index must fail that check and pass every other check. These controls are validated before any command runs; they help catch unsound checks but do not establish quality or completeness. Unknown case and check properties are rejected.

Commands read only the explicitly named local files, do not invoke a solver or execute case content, and make no network requests or file writes. Standard output contains JSON; diagnostics go to standard error. Exit status 0 means a valid view, rubric, or passing check; 1 means a valid answer failed a check; input errors exit 3. Avoid putting secrets or personal sessions in cases, answers, or captured output; the case and rubric commands deliberately print case content. This is a regression aid, not an isolation boundary for an untrusted solver.
