---
name: explain-results
description: Explain a technical result, incident or design decision to someone who lacks the original context. Use when readers need the reasoning and its limits. For a shorter summary use tldr and for wording edits use deslop.
---

# Reconstruct the reader's missing step

Choose the question the reader will ask after seeing the result. An operator may need to know whether to rerun a job. A maintainer may need to know which invariant changed. Give the same facts a different order for each audience. Follow the requested format and distinguish drafting a message from sending it.

## Connect the evidence to the conclusion

- Name the affected object, the operation and the observable consequence. Introduce an unfamiliar term at its first useful example. Preserve exact names when readers need to find a control, log entry or declaration.
- Explain the one mechanism or assumption that makes the result follow. For a measurement, give the comparison and denominator. For a design decision, identify the rejected option and the constraint that made it costly. Link to the specific test, record or diagram the reader can inspect.
- Walk one input through the mechanism. Change a single detail that would change the answer. If the change makes no difference, check whether the example actually illustrates the decision.
- Preserve material uncertainty in the sentence it qualifies. When evidence establishes only a symptom, leave the cause open. End with the action or decision the reader can now take, if any.

## Check the explanation in isolation

For collaborative documentation, identify the decision, audience, known facts and open assumptions before drafting. Resolve the section with the most uncertainty first. For each revision record the change and the evidence that caused it. Test the draft with a reader who has only the document. Ask them to locate a specific instruction, predict the effect, and explain what to do if it fails. Correct ambiguous passages and repeat the same check. Use `diagrams-and-data` when relationships are easier to inspect visually.

Read the opening and example without the conversation. Resolve dangling references such as “the new path.” Recompute any quantities and ask whether a plausible reader could infer a stronger claim than the evidence permits. For a review identify the missing link and its consequence. For a requested rewrite return the finished text.

Suppose a report says “98% complete” after scanning 98 directories out of 100. For an operator, write “The scan finished 98 of 100 directories. The remaining two hold most of the files, so the directory count gives us no reliable finish time.” For the maintainer, explain that the progress counter advances once per directory and identify the file or byte measurement needed to estimate remaining work.
