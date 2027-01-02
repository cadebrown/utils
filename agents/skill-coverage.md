# Which skill fits the task?

Choose the operation first. “Did we already agree to this?” calls for a history lookup. “Can someone else finish this?” calls for a handoff. “Is the previous run still active?” calls for a live check. A single project can need all three at different times.

These are synthetic exercises for the skills in this directory. See the [agent guide](README.md) for installation and client checks. The [integration profile](../integrations/README.md) supplies conversation search separately. Installing instructions does not create a browser connection, an account, a runner or a measurement service.

## Organize and recover work

| Skill | Exercise | What a useful result shows | Nearby request |
| --- | --- | --- | --- |
| [delegate](skills/delegate/SKILL.md) | Divide an importer change and a report audit between two workers. | Separate write ownership and a check that code `007` survives both stages. | A small direct edit needs no worker. |
| [long-running-work](skills/long-running-work/SKILL.md) | Resume a 12-part export after losing the connection. | The run identity and which outputs passed validation before any retry. | A request for a progress sentence needs no new job. |
| [handoff](skills/handoff/SKILL.md) | Leave a paused export for the next operator. | The first safe observation, evidence locations and the condition for completion. | Use a live check to answer whether the export finished. |
| [conversation-search](../integrations/skills/conversation-search/SKILL.md) | Find the palette choice that followed a rejected suggestion. | The speaker and decision in context, with current implementation checked separately. | Search the source tree to learn today's configured color. |
| [agent-usage](skills/agent-usage/SKILL.md) | Compare two requests, one with a zero charge and one with a missing charge. | Two requests, one priced record and an unknown total. | Use history search for the decision discussed in a session. |
| [capture-eval](skills/capture-eval/SKILL.md) | Turn a lost leading zero into a regression case. | The solver sees the task, the grader rejects a number in place of the string and accepts an alternative explanation. | An ordinary parser fix belongs in the parser's own tests. |

## Investigate and explain

| Skill | Exercise | What a useful result shows | Nearby request |
| --- | --- | --- | --- |
| [research](skills/research/SKILL.md) | Compare two importers for one very large record. | Versioned evidence about chunking and the measurement still needed to bound memory. | A rewrite of supplied copy needs no new sources. |
| [source-review](skills/source-review/SKILL.md) | Reconcile a dated archive with a later publisher revision. | Separate findings for identity, earliest verified copy and permission. | Compare product behavior with research. |
| [scientific-review](skills/scientific-review/SKILL.md) | Assess an 80% success claim based on repeated attempts. | A denominator and the missing per-participant data. | Use lean to develop an unfinished proof. |
| [second-opinion](skills/second-opinion/SKILL.md) | Reassess a storage recommendation using restore measurements. | A judgment formed from original data and the condition that would reverse it. | A fixed pass criterion needs direct validation. |
| [domain-modeling](skills/domain-modeling/SKILL.md) | Model a successful pickup following one failed visit. | One shipment, two visits and distinct identifiers. | A spelling correction leaves the public schema intact. |
| [explain-results](skills/explain-results/SKILL.md) | Explain to an operator why 98 of 100 directories scanned gives a poor ETA. | The link between the counting unit and remaining work. | Use deslop when the reasoning is clear and only the prose needs editing. |
| [deslop](skills/deslop/SKILL.md) | Edit an announcement that excludes large accounts. | A shorter draft preserving the exclusion, units and uncertainty. | Use research for new factual claims. |
| [tldr](skills/tldr/SKILL.md) | Summarize a faster index that failed every accent test. | A short conclusion retaining the failure that paused release. | Skip the extra framing for a one-word response. |

## Build and verify

| Skill | Exercise | What a useful result shows | Nearby request |
| --- | --- | --- | --- |
| [runtime-tools](skills/runtime-tools/SKILL.md) | Choose how to test a new fixture in an existing workspace. | The locked runner, relevant target and cost of introducing another tool. | Use environment when the runner is missing. |
| [environment](skills/environment/SKILL.md) | A command works in a shell but fails in an editor. | The declared version and actual resolution inside each available context. | A failing assertion with the right toolchain needs debugging. |
| [browser-workflow](skills/browser-workflow/SKILL.md) | Change one of two identically named rows in a demo app. | Only the intended row changes, including after reload and on a narrow screen. | Use desktop-control for the native save sheet. |
| [agent-chrome](skills/agent-chrome/SKILL.md) | Open a signed-in page, then a local fixture, on a machine with and without a display. | The signed-in page uses the shared profile, the fixture stays isolated, and a login wall stops for a person. | Use browser-workflow for the page interaction itself. |
| [desktop-control](skills/desktop-control/SKILL.md) | Export page 2 of a three-page sample. | The output reopens with one page and the expected heading. | Use a browser driver for the page that initiated a download. |
| [lean](skills/lean/SKILL.md) | Prove that a particular grouping of tiles exists. | The right theorem and an axiom report, without an unsupported uniqueness claim. | Use scientific-review for final proof certification. |
| [mlir](skills/mlir/SKILL.md) | Reduce a compiler input that gives the wrong value. | The reduced input retains the symptom while unrelated failures fail the control. | Use native-debug for an unrelated program crash. |
| [native-debug](skills/native-debug/SKILL.md) | Explain a hang in the project's own image exporter. | Comparable thread observations and an account of which thread could make progress. | Choose a profiling tool with runtime-tools. |
| [git-workflow](skills/git-workflow/SKILL.md) | Prepare a change when unrelated edits are already staged. | The intended paths remain distinguishable and unrelated work stays intact. | A review request alone gives no authority to commit. |
| [pull-request](skills/pull-request/SKILL.md) | Draft a change for a responsive preview. | A reproducible walkthrough, actual screens with invented data and untested targets. | A local draft needs no publication. |

## Check a skill in a client

Before a live exercise, check `setup agents list skills --find TERM` and
`setup agents skills`. Use `setup tools --commands TERM` to find executables,
then check the process that will actually run them. A named skill does not
provide an account, a running editor, profiling permission or a GPU.

### Workstation exercises

| Skill | Exercise and acceptance check | Control or missing prerequisite |
| --- | --- | --- |
| [binary-inspection](skills/binary-inspection/SKILL.md) | Compile a small function with debug information. Verify the correct architecture, exported name and debug records. | Recompile without debug information. A matching symbol alone cannot recover line tables. |
| [concurrency-debug](skills/concurrency-debug/SKILL.md) | Explain a fixture where a worker holds a mutex while waiting for a callback requiring it. Trace both ownership edges. | A thread waiting for an independent timer has no such cycle. |
| [performance-tracing](skills/performance-tracing/SKILL.md) | Attribute repeated helper growth to parent and start time before and after an idle period. | A single shared service surviving intentionally is separate from one new process per invocation. |
| [compiler-development](skills/compiler-development/SKILL.md) | Simplify an IR function returning the sum of a variable and zero. Verify the returned variable. | Ensure FileCheck rejects the same function returning a constant. |
| [gpu-kernels](skills/gpu-kernels/SKILL.md) | Test a vector kernel on a partial last tile. Verify the final element independently before measuring duration. | A skipped tail must fail. On a host without a device, report the missing run. |
| [blender-live](skills/blender-live/SKILL.md) | Add one generated object to a scene copy, rerun and reopen. Count the objects and inspect a preview. | A background result cannot prove a change in an open editor. |
| [media-delivery](skills/media-delivery/SKILL.md) | Inspect stream metadata and decode a one-second silent fixture. | A successful video decode says nothing about audio synchronization. |
| [mathematical-workbench](skills/mathematical-workbench/SKILL.md) | Simplify a rational expression and preserve the excluded input. | A numerical sample away from the singular point cannot establish the domain. |
| [scientific-simulation](skills/scientific-simulation/SKILL.md) | Compare constant acceleration against an analytic solution at three time steps. | Deliberately change the sign of acceleration. Refining the step must not hide the discrepancy. |
| [property-testing](skills/property-testing/SKILL.md) | Test ordering and multiplicity together on a short list with duplicates. | A sorted set passes ordering but fails multiplicity. |
| [web-delivery](skills/web-delivery/SKILL.md) | Build a small documentation project and check a deep link at two widths, including a fresh page load. | If only the dev server is available, leave production routing unverified. |
| [diagrams-and-data](skills/diagrams-and-data/SKILL.md) | Draw a build and test graph with a diagnostic branch. Check its rendered edges against the input. | Reversing a dependency must fail the semantic check even if the output is readable. |
| [language-tooling](skills/language-tooling/SKILL.md) | Compare parsing a chain of subtractions with an incremental edit. Check the resulting tree. | A parse without an error can still be associated incorrectly. |
| [interactive-systems](skills/interactive-systems/SKILL.md) | Replay an impact at two display rates with the same simulation clock. Verify the final position. | A near miss must not collide. Keep device performance open without a real adapter. |

### Acceptance procedure

1. In a disposable workspace, give the client the exercise without the skill name or expected result. Check which instructions actually loaded, the actions taken and the resulting artifact. If the client cannot show the selection, record it as unknown. A listed skill establishes discovery only.
2. Try the nearby request in a fresh context. Check for unnecessary work or side effects. For a controlled comparison hold the client, model, settings, input and tool access fixed. Record each run's actual environment.
3. Remove a relevant prerequisite in the fixture. With no browser driver, a screenshot can support a visual review but a click remains untested. With no job handle or access to the runner, job status is unknown. With no usage records, a zero bill would be unsupported.
4. For objective answers, use the [offline evaluation example](evals/README.md) to check the grader before testing an agent. Review unsupported claims and side effects separately. Keep fixture answers and reviewer notes out of the solver's context.

Use only authorized tools for live exercises. The examples require no publication, account changes or access to real conversations. A dry run should describe the action and the evidence needed for success.
