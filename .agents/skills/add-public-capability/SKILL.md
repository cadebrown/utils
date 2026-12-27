---
name: add-public-capability
description: Develop a reusable feature in this public utilities repository, including a working example, verification, and review for release. Use for new commands, modules, profiles, or shared workflows. A single consumer's selection belongs in that consumer's project.
---

# Add one capability an independent user can exercise

Read the repository's `AGENTS.md`, applicable nested instructions, and `docs/SUMMARY.md`. Check the Git root, worktree, branch, remote if configured, and outstanding edits. If the requested checkout is missing or ambiguous, establish the intended source before writing. Keep concurrent work separate.

## Define the public behavior

Describe an input, a visible outcome, and a failure case. Compare the existing tool or native setting with a new implementation. Follow `docs/utilities.md` where applicable. If a documented invocation solves the problem, a tested guide may suffice. Keep local choices and real records in their own project. Never search for or import an adjacent consumer.

Build the smallest complete path with invented data, an explicit override for opinionated defaults, and a way to undo persistent changes. Preserve standalone use where practical. For example, a shortcut conflict checker can accept two example bindings and report both actions and the shared context. The reader supplies their own bindings.

## Demonstrate and review

- Exercise the example without a consumer checkout, including a real failure such as an unreadable input. For a state change, verify the preview, intended scope, repeat application, and reversal in a disposable target. Never activate the user's system as a test.
- Document prerequisites, usage, recovery, and platforms actually checked. Build changed handbook pages with `mdbook build` and inspect navigation, search, links, and narrow and wide layouts. If a prerequisite is missing, record which checks remain open.
- Inspect the complete proposed public change, including new files, generated output, search data, attribution, commit metadata, and proposed release text. Remove private details and exclude material with unresolved rights. Keep private review notes elsewhere.
- Prepare a local PR draft with the intended destination, reason, example, test outcomes, and remaining limits. A trusted task may permit a scoped local commit once work is complete and verified under the applicable instructions. Check the staged diff and leave unrelated edits untouched. A local commit grants no permission to publish.

Obtain explicit authorization covering the first public push and any PR creation, visibility change, merge, or deployment. Honor existing authorization for the specific action. Each consumer chooses independently whether to adopt or activate the result.
