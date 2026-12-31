---
name: diagrams-and-data
description: Turn a workflow, data comparison or system architecture into a useful diagram, chart or interactive explanation. Use for auditable visual reasoning. Skip decorative art and one-line factual answers.
---

# Decide what the reader needs to see

Identify the audience, question and one conclusion that should survive a quick glance. Separate measured, inferred, projected and simulated values. Preserve source date, units, denominator and missing observations. Before polishing, have a reader try to identify the conclusion and the main caveat.

| Question | Starting representation | Verify |
| --- | --- | --- |
| What depends on this? | Directed graph with a clear flow and labeled exceptional paths | Every edge has an owner and direction. Identify cycles and boundaries. |
| What changed? | Aligned before/after points, a short table or small multiples | Keep scales comparable. Show absolute and relative changes with units. |
| When do tasks overlap? | Common time axis with one lane per resource | Use a single time base. Distinguish waiting, execution and missing spans. |
| What happens if a parameter changes? | A small model with one useful control and current values | Recompute the result from the same data. Check both endpoints and the default. |

For a portable diagram use a trusted local Graphviz or project Mermaid renderer. A small source such as `digraph build { rankdir=LR; source -> compile -> test; compile -> diagnostics; }` can be rendered with `dot -Tsvg build.dot -o build.svg` in a disposable directory. Keep the editable source alongside a static export. Use TypeScript and accessible SVG or the client's built-in visualization surface for interaction.

Check the rendered labels, clipping, crossings, color contrast, dark and light backgrounds, keyboard controls and narrow layouts. Give a short textual alternative. For a chart, verify a representative value manually and ensure missing values are not plotted as zero. Preserve a readable fallback if scripts or remote assets fail.
