---
name: handoff
description: Prepare or update a standalone Markdown handoff so another person or agent can resume a task with evidence, decisions, and a safe next action. Use for transfer of work or session continuity. A quick status answer alone does not need a handoff.
---

# Leave a usable point of resumption

Identify the task, recipient, and destination. Use the supplied material and directly relevant records available to that audience. Check volatile facts with a narrow read-only observation if possible. Date the snapshot, including the time zone when timing matters. Mark stale or inaccessible evidence and explain what could change the next action.

## Write one document

Lead with the goal, outcome, and where to pick up. For finished work, point to the deliverable and how to verify it. For unfinished work, specify the first safe check, what result to look for, and what would count as done.

Choose the supporting details the successor will need.

- **Decisions** — Record the constraint that drove each choice. Distinguish ideas under consideration from choices already made. Preserve explicit scope, approvals, exclusions, and outstanding decisions.
- **Evidence** — Link important claims to the exact record, revision, or artifact. For research include decisive search terms, filters, dates, and useful negative results. Distinguish an empty search from denied access.
- **Working state** — Identify the relevant environment, working directory, branch, pending edits, and active work. Pair commands already run with concise results. Label proposed commands separately and identify effects. For a live operation, show how to check its identity and progress before anyone retries it.
- **Failed approaches** — State what was tried, the symptom or result, and why a repeat would fail or what new evidence would justify retrying.

Use the requested file or update the existing handoff for this task when authorized. Preserve earlier findings that still matter. Avoid overwriting unrelated notes. If no safe destination is established, return the Markdown in chat. Keep secrets, temporary access links, private transcripts, and inaccessible personal details out. A handoff grants no new authority to contact others, restart work, push, or activate changes.

Read back saved work and check that references resolve where possible. Identify any unverified ones. Confirm the next person can act without the conversation and can tell which actions already happened.

## Example excerpt

**Archive conversion, 14 May 2030 at 10:20 UTC** — Worker 17 completed 34 of 50 batches. The second disk filled during batch 35. The input archive is intact.

From the conversion directory, inspect `tail -n 5 run-17.log` and `df -h output`. Check whether worker 17 is still running before scheduling another conversion. Releasing space requires the storage owner's decision. Completion requires 50 verified output checksums.
