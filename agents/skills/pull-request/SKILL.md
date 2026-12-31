---
name: pull-request
description: Draft, audit or update a pull request with a short walkthrough, real verification and reviewable visuals. Use for nontrivial changes, requests for review and revisions after feedback. Follow the user's scope and publication permissions.
---

# Prepare a decision someone can make

Read the repository template and the destination branch. Check both Git roots if the project uses a submodule. Confirm the merge base, outgoing history, staged files and any unrelated local edits. Use the git-workflow skill for commit and publishing boundaries.

## Draft from the actual change

Use `setup review --base origin/main --draft` in a repository with this template. Choose the real base if different. The map covers committed changes only. Review the actual diff before describing it. Save drafts outside tracked files and keep an author's existing text intact when updating a PR.

Lead with one plain TL;DR sentence. Give a short before-and-after walkthrough using a command, interaction or example a reviewer can reproduce. Put implementation detail below that. Explain any choice that requires human judgment. Apply the deslop skill to the finished prose.

## Review independently

- Start with the original need. What evidence connects the change to the cause? Would it help another case with the same cause and preserve ordinary use? Check the failure, normal behavior and rollback where relevant. Report what ran, platform, result and gaps.
- For risky changes, ask an independent reviewer to examine the highest-impact failure with the patch and its assumptions. Resolve findings or record remaining concerns. Never present a checklist as an independent review.
- Inspect permissions, credentials, dependencies, generated files, privacy and ownership. For pinned dependencies verify a fresh consumer can obtain the exact revision.
- For a visible change, capture the real interface at useful sizes and inspect it. Use invented inputs for public examples. Describe the action, platform and any simulated state. Use a diagram to explain nonvisual relationships. Check image links at the reviewed revision and avoid private or expiring URLs in public text.
- Run `setup review --base origin/main --body /path/to/draft.md`. Its check covers structure and common visual changes. Confirm accuracy yourself.

## Offer the review

Show the title, destination, short walkthrough, main trade-off and visual evidence. Get missing authorization before external writes. For authorized publication push only the intended branch, open or update the matching PR and verify its base, head, description and checks. Fix failures within scope. Leave the acceptance decision with the reviewer. A push or PR request does not authorize merging, deployment or activation.
