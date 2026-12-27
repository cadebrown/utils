# Repositories and worktrees

Use the same checkout for ordinary changes. A public submodule is a Git repository in its own right. Check the repository root, branch, active worktree and uncommitted changes before editing. A fresh clone of the parent may leave its submodule on a detached HEAD. Create or select an appropriate branch before working there.

A portable change should stand on its own. Use synthetic data and test without any private repository. Each private consumer records a reviewed submodule commit. Avoid a second independently moving Nix input for the same public source.

## Parallel work

When separate tasks need isolation, create a separate parent worktree and initialize the submodule inside that worktree explicitly. Use separate branches in the public repositories. Do not assume uncommitted edits, ignored files or submodule branches are shared. Check Git's [worktree limitations](https://git-scm.com/docs/git-worktree#_bugs) before moving or removing an initialized checkout.

## Publishing a shared change

Inspect the staged diff and metadata in the public repository. Verify provenance, attribution, scope, example inputs and test results. Offer a PR describing the change and ask before pushing or opening it. A consumer can test a local candidate first. Distribute a new parent pointer only after its public commit is available to the intended audience.
