# Review a change

A reviewer should be able to explain the effect in one sentence, see it working and decide what to accept. A nontrivial PR opens with that sentence and a short walkthrough. Keep the full test log in CI.

## From a commit to a review

Run these commands from the repository being reviewed. Fetch the intended base first. The comparison starts at the merge base of the selected branch and HEAD. Uncommitted edits are excluded.

```sh
just review
draft=$(mktemp)
just pr-draft > "$draft"
# Fill in the description and review the map before sharing.
just pr-check "$draft"
```

Choose an alternate base with `just review upstream/main`. For an exact pair of revisions use `setup review --base BASE_SHA --head HEAD_SHA --body FILE`. The tool reads Git locally. It never opens or edits a PR.

## A useful description

**TL;DR** The terminal view shows CPU history alongside memory, disk and the running configuration.

### Walkthrough

Run `setup tui`. The chart samples CPU use each second. Press Tab to inspect declared profile entries and q to return to the shell.

### Visual evidence

![A sample workstation with CPU history and a matching generation](review/tui.png)

The example uses invented readings. For a layout change show the affected sizes. For behavior without a screen, show a small input and output or a diagram. Keep every public fixture independent of private machines. Check the final image at the exact revision.

### Verification

Describe the environment, action and observed outcome. Include an edge case and the checks still needed on other targets. A screenshot alone cannot establish that terminal settings are restored on exit.

### Risks and rollback

Describe permission or data changes, who owns each file and how to restore the last working version. For this view, closing the terminal UI ends sampling. It writes no configuration.

### Review request

Ask a specific question, such as whether the CPU history or the active generation deserves the first row.

## What is automated

The GitHub review job runs on opening, editing and updating a PR. It compares the event's base and head, checks whitespace and posts a change map to the [Actions job summary](https://docs.github.com/en/actions/reference/workflows-and-actions/workflow-commands#adding-a-job-summary). Areas with changes get targeted prompts for compatibility, permissions, data ownership or recovery. The report does not send code to another service.

The description check expects the template's five second-level headings with substantive text, in addition to the opening TL;DR. HTML comments do not count. For known interface paths, include an inline Markdown image with alt text, a Mermaid diagram or a specific explanation beginning with “No visual change — ”. The checker recognizes a subset of Markdown and does not judge accuracy or fetch image links. A passing result never grants approval.

Use an independent reviewer for changes affecting access, durable data, activation or a public interface. Ask for a concrete failure case. Resolve the findings and refresh stale screenshots or summaries before handing the PR back. Leave acceptance, deployment and activation as separate decisions.
