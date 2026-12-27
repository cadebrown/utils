---
name: tldr
description: Write a TL;DR for a report, discussion, decision, or substantial progress update. Use for a quick takeaway or a short overview above longer evidence. Skip the extra heading for an already brief reply or a format that forbids it.
---

# Give the reader the conclusion first

Find the question the source answers. Select the outcome that changes what the reader should believe or do. For a decision, include the decisive trade-off. For an incomplete investigation, identify the unresolved question and the observation that matters most.

Start with **TL;DR** followed by one plain sentence, usually under 25 words. Name the subject and the result. Keep any limit that changes the conclusion, even if it takes a few more words. Match a requested length, language, or exact format in preference to this default.

If the user asks only for a takeaway, stop there. For a full report, follow it immediately with the evidence, scope, and next action as warranted. Let each detail add information. Keep essential facts visible in the response even when linking to a longer artifact.

Check each claim against the input. A plan can be approved while execution is pending. A smaller test population can yield a different result. Don't turn a correlation into a cause. If the source is unavailable, say what is missing and avoid guessing from a title.

## Example

A team tested a new search index on 500 English queries. Median latency halved, but all 12 queries containing accents returned empty results. The team paused rollout.

**TL;DR** The team paused the faster search index because all 12 test queries with accents returned no results.

If the reader asks for the latency numbers alone, give the measured change and sample directly.
