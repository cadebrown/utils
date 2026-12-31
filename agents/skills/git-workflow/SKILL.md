---
name: git-workflow
description: Prepare a scoped Git change, review ownership, make an authorized local commit, or prepare a pull request. Use for mixed worktrees, submodules, staged changes, and publication boundaries. A read-only review does not authorize repository changes.
---

# Keep each change attributable and reviewable

Check the requested action, repository instructions, and ownership of the affected files. From each intended checkout inspect `git rev-parse --show-toplevel`, `git status --short --branch`, `git worktree list`, and the configured destination. Do not expose embedded credentials. Identify the base, current branch or detached state, and any merge or rebase in progress. Follow the project's branch policy. A new repository may have no first commit or upstream.

If this environment uses rebase on pull, inspect divergence before pulling a shared branch. Auto-stash can produce a conflict when local edits are restored. Inspect any remembered conflict resolution in the working tree before staging. A narrow terminal can use `git -c delta.side-by-side=false diff`. A configured LFS filter can add a pre-push hook in a repository that uses LFS. Check its compatibility with the project’s own hook path.

## Separate existing work

Inspect `git diff`, `git diff --cached`, and relevant untracked files. Identify the user's edits and other sessions' work. If ownership is unclear, leave the ambiguous changes intact. Avoid broad staging, worktree cleanup, index resets, and history rewrites. Check relevant contribution rules and, on GitHub, the base branch's CODEOWNERS file for review routing.

Treat a submodule and its parent as separate repositories. Review the child revision and the parent's recorded pointer independently. Before publishing a parent that depends on a new child commit, verify a clean consumer can fetch that exact revision. A local child commit alone cannot establish that.

## Commit only the reviewed scope

For an authorized implementation, run the project's focused checks. In a trusted session where local commits are permitted, commit only completed, verified work. Otherwise leave the changes available for review unless an explicit commit was requested. Stage named paths or selected hunks and recheck `git diff --cached --check` and the complete staged diff. If unrelated staged edits remain, preserve them and stop before committing a mixed change. Verify the resulting commit, remaining diff, and branch afterward.

## Prepare the PR locally

For GitLab, inspect the selected host and project before using an authorized `glab` operation. Resolve the merge request's source project, target project and exact revision separately, particularly for forks. Read the pipeline result for that commit. A successful job belonging to another revision cannot verify the change. Keep the same approval boundary for creating, updating and merging a merge request.

Review the full outgoing history, diff against the intended base, authorship, generated output, and rights to publish. Draft the destination, base and head, title, reason, behavior, test results, and limits in local text. Even `gh pr create --dry-run` may push changes. For a draft-only request, avoid invoking creation commands.

Require explicit authorization covering a push, PR creation, merge, visibility change, activation, or deployment. Honor authorization already given for each action. Recheck the destination and revision immediately before publication. After an interrupted write, inspect remote state before retrying. Report the observed commit or PR link and any steps still pending.

See [Git status](https://git-scm.com/docs/git-status), [GitHub code owners](https://docs.github.com/en/repositories/managing-your-repositorys-settings-and-features/customizing-your-repository/about-code-owners), and [GitHub CLI PR creation](https://cli.github.com/manual/gh_pr_create).
