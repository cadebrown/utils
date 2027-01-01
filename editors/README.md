# Editors

Use VS Code for source and data. Helix remains the terminal editor. [Desktop and editors](../docs/desktop.md) covers selection, ownership and rollback.

```sh
setup settings diff --app vscode --app helix
setup extensions diff --json
setup openers diff
```

The Nix profile renders templates under `~/.config/setup/templates`. Compare a staged export before installing it with `setup settings diff --from /path/to/preview`. That directory contains `templates/`. Only diff accepts a staged export. Apply and rollback operate on the local account.

- `setup settings apply --app vscode` updates a writable settings file after comparing the last template, current user values and desired values. Close the editor before applying. A first adoption with a different value is a conflict. New releases preserve local edits when the preset itself is unchanged. Only one completed change is retained for `setup settings rollback`. An interrupted write must be recovered first. The JSONC editor adapter stores inverse edits and file hashes to avoid copying unrelated preferences. Keep receipts private, especially older ones that may contain complete files.
- Built-in targets include `vscode`, `cursor`, `helix`, `zed`, `linearmouse`, `omniwm` and `hammerspoon`. Select `antigravity` explicitly. The extra Code-family editors use a common subset of preferences. Each has its own extension host and licensing. Avoid installing Microsoft Marketplace extensions into other clients through this tool.
- The Mac adapter recognizes pre-existing absolute links from the VS Code and Grok Build user files to the matching `~/.config/vscode/settings.json` or `~/.config/cursor/settings.json`. It writes the regular destination and leaves the link intact. Other writable symlinks are refused. For XDG targets, a custom config directory must be inside the home directory. The setup templates use the fixed path above.
- [extensions.json](extensions.json) lists one explicit reason for every extension. `setup extensions apply` uses [the VS Code CLI](https://code.visualstudio.com/docs/configure/command-line). An optional `nixVersion` string pins an entry to the Nix extension set. Diff reports the installed and desired versions. Apply never installs pinned entries and refuses all installs if any pin is missing or mismatched; use the Nix set to reconcile them. Unpinned entries retain the Marketplace install behavior. It refreshes the inventory after installation and reports failures. No removals, forced updates or remote server changes. Use the Extensions panel for disabling or removing an extension. Check the publisher before approving a new dependency.
- [Openers](openers/README.md) controls desktop file associations separately. An installed language extension cannot redirect a Finder double-click.

## Keep one writer for VS Code settings

On each machine using the managed profile, open **Settings Sync: Configure…** in VS Code. Clear **Settings** and **Extensions**. Preserve every other category as chosen, including Keyboard Shortcuts and User Snippets. Open the command again to verify. Do this before adopting templates and again on a new installation. Leave cloud data intact. This is a client preference and the profile never signs into a sync account.

[Microsoft's sync guide](https://code.visualstudio.com/docs/configure/settings-sync) describes how local and remote edits merge. Leaving Settings enabled can bring back unmanaged preferences or synchronize machine-specific store paths in ordinary user settings. Leaving Extensions enabled lets another device propose an extension installation or removal. Machine-scoped settings have their own exclusions and Remote SSH has a separate extension host. Check remote compiler paths on the remote machine.

If a previous ignore list includes entries starting with `-`, inspect those separately. They opt specific keys back into sync. Keep application credentials out of global settings, shared templates and project files. To restore sync, review **Settings Sync: Show Synced Data**, then re-enable the categories individually. Resolve conflicts in the diff editor before the next setup comparison. Turning sync off on all devices or clearing cloud data is unnecessary.

## Share settings across VS Code, Grok Build and Antigravity

Use `grok-build` to open the editor. Its profile and settings target retain the vendor's `cursor` ID. Keep the editor profile in `Cursor/User` and the project rules under `.cursor`. The [Grok terminal](https://docs.grok.com/build/overview) uses `grok` and `.grok` independently.

Put common JSON preferences in `options.editors.sharedSettings`. Use `settingsByEditor.vscode`, `.cursor` or `.antigravity` for differences. The editor preset applies first, followed by shared settings and the individual editor’s overrides. Objects merge recursively. Arrays and scalar values replace the previous value. Quote dotted keys so the editor sees the literal setting name.

```nix
options.editors = {
  workstation = true;
  sharedSettings = {
    "editor.rulers" = [ 80 120 ];
    "[python]"."editor.formatOnSave" = true;
  };
  settingsByEditor.cursor."editor.rulers" = [ 90 ];
  settingsByEditor.vscode."files.associations"."*.demo" = "plaintext";

  # Declare only providers available in each fork’s own profile.
  forkExtensions.cursor = [ "enkia.tokyo-night" "charliermarsh.ruff" ];
  forkExtensions.antigravity = [ "llvm-vs-code-extensions.vscode-clangd" ];
};
```

All three editors use the configured monospace font (Ubuntu Mono by default). In this example Grok Build gets a single ruler at 90 and keeps its Python navigation provider. VS Code retains the built-in file associations alongside `*.demo`. Keep workspace trust, untrusted file opening, tool approvals and automatic updates out of the overlays. Use the dedicated `untrustedFiles`, `trusted` and `autoApproveTools` options for policy. Nix templates are readable in the store. Never include account values, tokens or private paths.

The full workstation selects clangd, ty and Ruff for both optional forks. A requirement is an expectation, not an extension installer. Check availability in each fork's own supported gallery before applying its settings. If a provider is unavailable, remove its ID from that fork's selection and preview again. Check for other Python and C++ providers in each active workspace. Disable competing diagnostics after verifying the new provider.

The full preset uses sticky scroll, active bracket guides, side-by-side whitespace-sensitive diffs, 50,000 lines of terminal history and local file history. It retains a deletion confirmation. Format explicitly or set a project-specific format-on-save rule. Trusted VS Code profiles also request notebook chat and next-edit suggestions, leaving Copilot suggestions off for YAML. These settings do not grant provider access.

All three editors open a new untitled file at startup, use zoom level one and prefer the first suggestion. They recognize TypeScript and TSX without a third-party extension. VS Code and Antigravity wrap chat code blocks and hide the empty-editor hint. Grok Build uses compact ungrouped conversations, wraps composer code and leaves YAML out of Cursor Tab completions. Override `settingsByEditor.cursor."cursor.cpp.disabledLanguages" = [];` to restore Tab suggestions for YAML.

VS Code selects extension defaults from its catalog after group and exclusion filters. Each fork starts with an empty list. The following IDs select additional settings.

| Extension | Settings supplied |
| --- | --- |
| `enkia.tokyo-night` | Apply the profile’s VS Code theme, Tokyo Night by default. |
| `llvm-vs-code-extensions.vscode-clangd` | The workstation launches the pinned clangd directly with background indexing and clang-tidy. It owns C, C++, Objective-C and CUDA formatting, diagnostics and hints. |
| `ms-vscode.cpptools` | Retain PlatformIO's dependency. With clangd selected, turn off Microsoft IntelliSense, formatting and duplicate clang-tidy checks. |
| `vadimcn.vscode-lldb` | Use the selected LLVM release's shared library in CodeLLDB on the workstation. |
| `unifiedjs.vscode-mdx` | Select this provider for MDX formatting. |
| `llvm-vs-code-extensions.vscode-mlir` | The workstation supplies absolute [MLIR, PDLL and TableGen server paths](https://mlir.llvm.org/docs/Tools/MLIRLSP/) from one LLVM package. |
| `ms-vscode.cmake-tools` | Use managed CMake, CTest and Clang. Prefer Ninja, honor available project presets and export the compile database. Keep project arguments in project presets. |
| `platformio.platformio-ide` | Use the Nix PlatformIO Core and leave project platforms to the project. |
| `rust-lang.rust-analyzer` | Follow the project toolchain through the `rust-analyzer` executable. |
| `leanprover.lean4` | Ask before installing a requested Lean toolchain. |
| `jnoortheen.nix-ide` | Enable nixd with nixfmt. |
| `james-yu.latex-workshop` | Build explicitly. |
| `ms-python.vscode-python-envs` | Prefer uv and [leave terminal activation manual](https://code.visualstudio.com/docs/python/settings-reference). With only the Python extension, use its older activation switch. |
| `astral-sh.ty` | Use ty from the environment and disable the Microsoft Python language server. |
| `charliermarsh.ruff` | Enable Ruff from the environment, select the Python formatter and organize imports on explicit save. |
| `redhat.vscode-yaml` | Format YAML and Compose with the same provider. Compose uses two spaces and suggests keys in strings. The GitHub Actions language override also needs the workflow extension. |
| `astro-build.astro-vscode` | Enable content IntelliSense for projects that support it. |
| `anthropic.claude-code` | Prefer the sidebar. Account access and permission prompts remain separate. |
| `donjayamanne.githistory` | Compare commit details side by side in trusted workspaces. |
| `ltex-plus.vscode-ltex-plus` | Use Nix’s local LanguageTool server for writing and research in trusted workspaces. |

For each declared fork, inspect `~/.config/setup/templates/<fork>-extension-requirements.json` and compare its IDs with the enabled extensions in that editor’s profile **before applying**. This list declares dependencies. It does not install or check extensions. On a fresh machine, supply missing providers through a supported channel for the fork or remove the IDs and rebuild. Check vendor-specific language providers separately. A VS Code extension setting cannot control every alternative implementation.

The C++ preset treats `.h` files as C++. For a C-only project, set `"files.associations": { "*.h": "c" }` in its workspace. MLIR extension 0.0.15 looks up relative server names inside the workspace, so the workstation uses absolute Nix paths. On an SSH remote, check the remote extension host has its own matching toolchain. An absolute path from another operating system may be unusable there.

[Zed](https://zed.dev/docs/languages/cpp), Helix and Neovim use the same Nix clangd. Run `hx --health cpp` to verify both the server and LLDB adapter. In a trusted disposable CMake project, create a fresh build directory and compare `clangd --check=example.cpp --compile-commands-dir=build` against the editor's diagnostics. Use the project's compiler flags and formatting style. Remove obsolete user-wide configure arguments only after moving required flags to the owning project. An existing CMake cache retains its initial compiler.

For Python, use the project interpreter and check the ty and Ruff output channels to verify which executables the extensions resolved. [Ruff](https://docs.astral.sh/ruff/editors/settings/) handles formatting and imports. ty provides navigation and auto-import completion. Neither editor needs a global interpreter path. The preset leaves format-on-type to the project.

Preview with `setup settings diff --app vscode --app cursor --app antigravity`. A newly managed key that disagrees with an existing user choice needs review. Resolve differences in the owning profile and preview again. To undo an applied change use `setup settings rollback` while its receipt is current.

## History, writing and video previews

VS Code’s Everyday group includes [Git History](https://marketplace.visualstudio.com/items?itemName=donjayamanne.githistory). The Mathematics group includes [LTeX+](https://marketplace.visualstudio.com/items?itemName=ltex-plus.vscode-ltex-plus). The workstation profile supplies [the server root](https://ltex-plus.github.io/ltex-plus/settings.html#ltexltex-lspath) through Nix so the extension does not need to download it into the immutable extension directory. Keep the HTTP server setting empty for local checks. The preset disables both extensions in [Restricted Mode](https://code.visualstudio.com/docs/editing/workspaces/workspace-trust). Leave Workspace Trust enabled, and review an unfamiliar folder before trusting it.

Use `options.editors.exclude = [ "donjayamanne.githistory" "ltex-plus.vscode-ltex-plus" ];` to omit both from VS Code. The profile drops the server package when no selected editor needs it. See the [version and license notes](extra-extensions.md) for release dates, MP4 support and fork limitations.

## Optional 1Password integration

Select the [official 1Password extension](https://marketplace.visualstudio.com/items?itemName=1Password.op-vscode) on workstations that have the [desktop app and CLI integration](https://developer.1password.com/docs/vscode/). Leave it off on other hosts. The extension runs in the local VS Code UI, including when editing over Remote SSH.

```nix
options.editors = {
  workstation = true;
  extensionMode = "staged";
  withOnePassword = true;
};
```

Keep the `Everyday` group selected. The locked nixpkgs input supplies `1Password.op-vscode` 1.0.5. Nix keeps its upstream license notice and uses the same immutable index as the other extensions. The [MIT license](https://github.com/1Password/op-vscode/blob/v1.0.5/LICENSE) requires retaining that notice when redistributing the software. [1Password services have separate terms](https://github.com/1Password/op-vscode/tree/v1.0.5#readme).

In the Command Palette, run `1Password: Choose account` and `1Password: Choose vault`. Keep secret references enabled. Account and vault choices stay in the local client. Do not commit them in editor settings.

For a staged profile, check the complete candidate with a disposable user directory. This only lists extensions.

```sh
code --extensions-dir "$HOME/.config/setup/vscode-extensions" \
  --user-data-dir "$(mktemp -d)" --list-extensions --show-versions
```

Look for `1Password.op-vscode@1.0.5` and compare the remaining IDs and versions with the previous set. For an already managed profile, leave `extensionMode = "managed"` and run the same check with the built candidate's `share/vscode/extensions` directory. Avoid modifying the live directory with Marketplace install commands. Disable `withOnePassword` and rebuild to remove the selection. Account sign-in and CLI approval stay local.
