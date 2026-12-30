# Editors

Use VS Code for source and data. Helix remains the terminal editor. [Desktop and editors](../docs/desktop.md) covers selection, ownership and rollback.

```sh
setup settings diff --app vscode --app helix
setup extensions diff --json
setup openers diff
```

The Nix profile renders templates under `~/.config/setup/templates`. Compare a staged export before installing it with `setup settings diff --from /path/to/preview`. That directory contains `templates/`. Only diff accepts a staged export. Apply and rollback operate on the local account.

- `setup settings apply --app vscode` updates a writable settings file after comparing the last template, current user values and desired values. Close the editor before applying. A first adoption with a different value is a conflict. New releases preserve local edits when the preset itself is unchanged. Only one completed change is retained for `setup settings rollback`. An interrupted write must be recovered first. Review rollback receipts as private data.
- Built-in targets include `vscode`, `cursor`, `helix`, `zed`, `linearmouse`, `omniwm` and `hammerspoon`. Select `antigravity` explicitly. The extra Code-family editors use a common subset of preferences. Each has its own extension host and licensing. Avoid installing Microsoft Marketplace extensions into other clients through this tool.
- The Mac adapter recognizes pre-existing absolute links from the VS Code and Cursor user files to the matching `~/.config/vscode/settings.json` or `~/.config/cursor/settings.json`. It writes the regular destination and leaves the link intact. Other writable symlinks are refused. For XDG targets, a custom config directory must be inside the home directory. The setup templates use the fixed path above.
- [extensions.json](extensions.json) lists one explicit reason for every extension. `setup extensions apply` uses [the VS Code CLI](https://code.visualstudio.com/docs/configure/command-line). An optional `nixVersion` string pins an entry to the Nix extension set. Diff reports the installed and desired versions. Apply never installs pinned entries and refuses all installs if any pin is missing or mismatched; use the Nix set to reconcile them. Unpinned entries retain the Marketplace install behavior. It refreshes the inventory after installation and reports failures. No removals, forced updates or remote server changes. Use the Extensions panel for disabling or removing an extension. Check the publisher before approving a new dependency.
- [Openers](openers/README.md) controls desktop file associations separately. An installed language extension cannot redirect a Finder double-click.
