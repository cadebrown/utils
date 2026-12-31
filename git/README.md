# Git defaults

This optional profile installs Git LFS, GitHub CLI (`gh`), GitLab CLI (`glab`),
Delta and Difftastic alongside Git. Shared behavior lives in
`~/.config/git/config`. Set the author for the current context in
`~/.gitconfig` or a repository's own configuration. Keep signing keys in
their own provider. Review any existing overrides in `~/.gitconfig` and
check both `git var GIT_AUTHOR_IDENT` and `git var GIT_COMMITTER_IDENT`
in the intended checkout. Publishing commits exposes the selected address.

`gst` in the shell profile runs full `git status`, including branch, upstream,
stash and submodule information, and accepts ordinary status arguments. The
Git aliases `lg`, `ds`, `dc`, `dw`, `last` and `praise` provide log, diff and
blame shortcuts. `git dft` uses Difftastic for a structural diff. Normal Git
diffs use Delta side by side. Interactive patch selection uses Delta's
color-only mode to preserve patch lines. For a narrow terminal, use
`git -c delta.side-by-side=false diff` for a single-column diff, or set
`delta.side-by-side` to `false` in a local override.

`git branches` shows tracking details in recent-commit order. `git ahead`
lists local commits missing upstream and `git behind` lists incoming
commits. The shell equivalents are `gb`, `gahead` and `gbehind`. Both log
queries use the last fetched state and require a configured upstream.

Fetching prunes remote-tracking branches. Pushing can set the upstream on the
first push and adds the force-if-includes safety check to force-with-lease.
Pull rebases local commits onto the fetched upstream. Rebase and merge can
auto-stash local changes and restore them afterward. Git records conflict
resolutions for reuse, but leaves the result unstaged for review. It does not
update other branch refs during a rebase. LFS filters apply only to files marked
as LFS in attributes. Git LFS may install its pre-push hook in a repository when it
processes an LFS-tracked file. It needs that hook to upload LFS objects on push.
If a repository already has a pre-push hook, review and integrate the LFS
hook instructions from `git lfs install --manual` before pushing. Preserving
the existing hook alone does not upload LFS objects. The profile does not set
a global hook path or run an installation command.

The global ignore covers common OS and editor debris and local `.env` files.
Project build outputs, logs, `.vscode`, `.pem` files and `.env.example` stay
visible. Review `git status` and the project's ignore rules for sensitive files.
To roll back, restore the previous Git config and ignore file. Run
`python3 git/tests/smoke.py` with Git, Git LFS, Delta and Difftastic on PATH to
exercise the profile in temporary homes and repositories.
