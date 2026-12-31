# Desktop and editors

Press **F12** to bring a shell over the current work. Press it again to return to the editor. Use **Mod + Return** for an independent window and **Mod + B** for a new Chrome window. Mod is right Option on macOS and Super on Linux. Firefox stays available.

See the complete preset before installing anything.

```sh
just keys --workstation F12
just keys --workstation --html > workstation.html
```

![The offline guide filtered to F12 on both desktops](review/workstation-quick.png)

[Phone view](review/workstation-phone.png) · [Keybinding conventions](keys.md) · [Shells and remote sessions](sessions.md)

## What stays together

| Displays | Primary | Secondary | Third |
| --- | --- | --- | --- |
| One | 1–9 | | |
| Two | 1–3 | 4–9 | |
| Three | 1–3 | 4–6 | 7–9 |

Use Mod plus a digit to follow a workspace. Add Shift to move a whole column. Left walks down a stack before crossing left. Right walks up before crossing right. Up and Down change workspaces. On Linux, Super + wheel changes workspaces with a 150 ms cooldown. Add Shift to move across columns. Control with Up or Down moves one window inside its stack. Brackets join or split a column. Page Up and Page Down change displays. Add Shift to move the column to that display's active workspace.

The [niri session](https://niri-wm.github.io/niri/Configuration%3A-Named-Workspaces.html) gives each number a stable name. The display service uses the compositor's event stream and workspace IDs. Explicit output names rank first, followed by logical position. On macOS, [OmniWM](https://github.com/OmniNull/OmniWM/tree/v0.9.5) owns the three roles. The script reads the displays holding workspaces 1 and 4 and folds the last group onto the second display when the third is absent. Its commands are directional. Use **Arrange numbered workspaces** to retry after fullscreen or a display transition. A moved column may return at a different horizontal position.

## Select the preset

Use the [profile](profile.md) with a package policy that permits the chosen applications. This example selects the shared theme and a desktop with a local clipboard history. Omit `clipboardHistory` to leave persistent capture off. The desktop's launch commands assume the Rex selection for the Mac. Keep the same shell for ordinary terminals and the remote profile.

```nix
let
  theme = { font = "Ubuntu"; mono = "Ubuntu Mono"; opacity = 0.90; };
  profile = {
    enable = [ "desktop" "editors" "remote" ];
    options = {
      remote = { rex.enable = true; interactiveShell = "zsh"; };
      desktop = {
        inherit theme;
        workstation = true;
        rexFirst = true;
        clipboardHistory = true;
        clipboard = { maxItems = 1000; hours = 72; };
        macos = {
          linearMouse = true;
          screenshotDirectory = "~/Pictures/Screenshots";
        };
      };
      editors = { inherit theme; workstation = true; };
    };
  };
  plan = utils.lib.mkProfile (profile // { inherit pkgs; });
in {
  imports = [ utils.homeManagerModules.default plan.desktopHome plan.remoteHome ];
  workstation = { enable = true; inherit profile; };
}
```

Import `plan.desktopSystem` in NixOS as well. On Darwin use `plan.darwinDefaults` for the selected system defaults. Keep the system session import separate from Home Manager. The workstation requires suitable unfree allowances for Chrome, VS Code and Rex. The Mac also uses Raycast and Firefox's binary release. Permission for one package should be scoped to that package.

Override swatches in `theme` with `#rrggbb` strings. The editor keys `vscode`, `helix` and `zed` take native theme names. A system appearance change cannot install a missing editor theme. Set `linuxOptions.outputs` only after identifying your physical outputs. The optional `macos.rules` accepts a bundle ID and a layout or first workspace.

## One owner for each shortcut

| Action | macOS | Linux |
| --- | --- | --- |
| Fresh terminal and browser | Hammerspoon asks Rex and Chrome for a new window | niri starts standalone Foot or Chrome with a new window |
| Quick terminal | Rex owns F12 through its [Quick Terminal settings](https://www.superlogical.com/rex/docs/reference/mac-settings) | niri calls [Ghostty's Wayland toggle](https://ghostty.org/docs/install/release-notes/1-4-0) |
| Application search | Raycast on Command + Space, OmniWM palette on right Option + Space | Fuzzel on Super + Space |
| Switch windows | AltTab on left Option + Tab, native Command + Tab for apps | niri focus and overview |
| Screenshot | Command + Shift + 3 for the main screen, 4 for a selection or window | Super + Shift + S for a selection, Control + Print for a screen, Alt + Print for a window |

### Switching windows on macOS

Select `alt-tab-windows` in `desktop.sections` to tune the primary AltTab shortcut. Hold Option and press Tab to cycle across apps, displays and Spaces. Use Shift to reverse and Escape to cancel. Release Option to focus a window. Hidden and minimized windows come last. Command + Tab remains the system app switcher.

The preset uses [AltTab 11.10.2 preference values](https://github.com/lwouis/alt-tab-macos/blob/v11.10.2/src/preferences/MacroPreferences.swift). Medium thumbnails, dark styling and release-to-focus work without the trial. Background capture can show the recording indicator and reveal private windows. Prefer a single login launcher. Use `managed-login` when Home Manager starts the app. Keep shortcut archives and app exceptions local.

Grant Device Control and Screen Recording to the exact installed bundle. Check the app after relaunch. If a prior copy has the same bundle ID and the app still asks, re-register only that app in the affected permission panel. To roll back, restore the previous settings receipt before removing the section. Review permissions separately.

### Rex tabs on macOS

With `desktop.rexFirst = true`, Rex shows vertical tabs on the left. The sidebar stays visible and toggling it keeps the window width. Compact panes have visible headers, full text opacity and an active border. Remote control and developer mode require the separate `nativeRex` opt-in. Linux terminal settings are independent.

Check **Rex → Settings → Interface** after applying the profile. Look for **Left**, **Always show** and **Compact**. A running client may still display old values after an update to macOS preferences. Compare the visible settings with `~/.config/setup/templates/rex-interface.txt`. If they differ, update those controls in Rex or reopen the app when sessions can be safely interrupted.

### Launcher and input

In Raycast, keep the standard application folders and include `~/Applications/Home Manager Apps` if Home Manager copies apps there. Add the directory from `~/.config/setup/templates/raycast-commands.txt` to Script Commands. Search for **New Rex Window** and check the other five entries. The path can change when the scripts change. Review macOS consent for each target as needed.

Hammerspoon handles plain Command + Shift + 3, 4 and 5 in the keyboard event tap. Control variants stay with macOS. Check Accessibility and Screen Recording for the active copy. After a reload, select a test rectangle with Command + Shift + 4, confirm a new file under `~/Pictures/Screenshots` and paste into a blank document. A still from the interactive toolbar also copies. A video stays on disk. If the clipboard changes during capture, the helper keeps the newer content when detected before the write. When screen access is missing, it passes the shortcut through to macOS. The adapter reports permission and write failures without including captured data.

### Menu bar and app ownership

The full Mac preset includes `visible-menu-bar`. It keeps the menu bar visible on the desktop and in full screen. Omit that section if you prefer automatic hiding. Thaw can stop arranging icons while the bar hides.

When a connected app reports a missing icon, check **System Settings → Menu Bar → Allow in the Menu Bar** first. Then open **Thaw → Layout** and move Stats and Tailscale from **Hidden** to **Visible**. In Simple Mode, use the sections preview. Confirm both still appear after changing workspaces. Thaw owns placement locally, so keep the display-specific layout out of shared preferences.

The `stats-refresh` selection sets the app updater to **Never**. Stats stores its [release schedule](https://github.com/exelban/stats/blob/v3.0.21/Kit/types.swift#L41-L59) as a string. A numeric value here does not change the sampling rate. Check General → Check for updates after relaunch.

The `menu-tools` defaults show CPU, GPU, RAM, network and disk activity together in Stats. Battery, Bluetooth and sensors are enabled where available. `workstation-permissions --app stats` explains why throughput can work while the network name is hidden. Review Location Services and Bluetooth separately in macOS. The command never reads device names or grants access.

Run `workstation-app-origins` after an installation or when the launcher shows duplicate results. Inspect each reported bundle, version and running path. Keep compatibility releases when they serve distinct projects. The command never moves an app, closes it or modifies a search index.

With `macos.linearMouse = true`, set `macos.mouseWheelPixels = 48` for twice the default vertical mouse distance. Horizontal scrolling stays at 24 pixels. Retain any additional device rules when reviewing the writable file.

On the Mac, set the [Rex Quick Terminal Window](https://www.superlogical.com/rex/docs/reference/mac-settings) to the active window's display, 100% width and height and 10% transparency. Reload Hammerspoon to release the old shortcut, assign F12 in Rex and enable **Close when focus is lost**. This keeps a visually prominent but inactive overlay from hiding the recipient of your typing. The underlying session continues when hidden. Confirm you can type immediately without clicking the panel. Read `rex-interface.txt` in the template directory for the selected values. Linux places Ghostty on the pointer display and moves the pointer with focus. Test a second press, held keys, pointer position and shell continuity. F12 takes precedence over editor and browser actions. Use the editor's Go to Definition command or Command/Control-click.

## Clipboard choices

**Mod + P** opens history when selected. Select one or more entries, copy, then paste in the target app. Some destinations accept only the first selected item. macOS uses a local AppKit picker. Linux uses an isolated [CopyQ session](https://copyq.readthedocs.io/en/latest/sessions.html). Disable any other history collector, including a launcher's clipboard feature. Selection alone does not add terminal text.

```sh
workstation-clipboard pause
workstation-clipboard resume
workstation-clipboard purge
```

The policy caps history at 1,000 entries and targets 72 hours. The Mac also caps individual entries at 8 MiB and total stored content at 64 MiB. CopyQ prunes at startup, before opening through the shortcut and every five minutes while running. Expiry is a housekeeping rule. A powered-off machine, old snapshot, another app's history or a backup can retain copies longer.

The Mac skips concealed, transient and autogenerated pasteboards and checks foreground app exclusions, including 1Password. An app can copy in the background. Linux relies on [CopyQ's secret marker handling](https://copyq.readthedocs.io/en/latest/security.html). Ordinary code, API tokens, private messages and screenshots may have no marker. Pause before handling sensitive material. History is local, readable by the same user and unencrypted at the application layer. Purge clears that history, leaving the active clipboard, saved screenshots and other stores alone. No SSH or device sync is configured.

## Review an editor

```sh
setup extensions diff
setup settings diff --app vscode
setup openers diff --json
```

Review the extension publishers and licenses. `setup extensions apply` installs only missing local VS Code IDs. It does not remove, force updates or automatically install into remote hosts. Existing extensions and their dependencies can overlap. Keep one owner per task.

| Task | Selection and trade-off |
| --- | --- |
| Proofs and notebooks | [Lean 4](https://github.com/leanprover/vscode-lean4), Jupyter, Quarto, LaTeX Workshop and Tinymist. Check the project toolchain or kernel before running anything. |
| Python | [ty](https://docs.astral.sh/ty/editors/) owns navigation and types. [Ruff](https://docs.astral.sh/ruff/editors/settings/) owns formatting and linting. Check older Pylance and Flake8 settings for duplicate diagnostics. |
| Rust, LLVM and GPU | rust-analyzer, CodeLLDB, [clangd](https://clangd.llvm.org/installation), CMake Tools and [MLIR](https://github.com/llvm/vscode-mlir). Nsight joins CUDA profiles. Keep Microsoft debugging tools if needed with their IntelliSense engine disabled. |
| Data | Rainbow CSV and TOML/YAML support for source. Use Data Wrangler, SQLite Viewer and Hex Editor for explicit inspection. A native workbook or project bundle stays with its app. |
| Web and tooling | Astro, MDX, Playwright, Markdown, Go, Lua, WGSL, nixd, GitHub reviews, Remote SSH and container tools. Prefer project pins and use [VS Code profiles](https://code.visualstudio.com/docs/configure/profiles) when a workspace requires different providers. |
| Secret references | Enable `options.editors.withOnePassword` with a staged or managed workstation profile to include [1Password for VS Code](https://www.1password.dev/vscode). Keep the Everyday group selected. Choose the account and vault locally and leave secret references enabled. |

The catalog is selectable by `options.editors.groups` and individual IDs in `options.editors.exclude`. Choosing a group does not pin Marketplace releases. Check installed versions in `setup extensions diff --json`. Separate the local client, remote extension host and project language server.

`setup settings diff` compares the previous accepted template, current file and proposed values. Review each conflict before running `setup settings apply --app vscode`. On a first conflict, choose the preferred value in the template or app. A subsequent diff must be clean of conflicts before applying. Close the editor first. The tool preserves local-only changes, refuses unknown symlinks, and treats Luau and Lua scripts as whole files. `setup settings rollback` restores the latest application if no one has edited its results. Recover an interrupted application with rollback before retrying. Home Manager files and nix-darwin defaults follow their native ownership model.

The default for unfamiliar files is a separate restricted window. Set `options.editors.untrustedFiles = "open"` to use the current window. That choice lets an unfamiliar file share a trusted window. Check [Workspace Trust](https://code.visualstudio.com/docs/editing/workspaces/workspace-trust) separately for new folders.

`setup openers apply` is a separate action. It registers document types, never all binaries or folders. The Mac probe asks Launch Services about temporary sample URLs. On systems where Apple's transport type lists **only .ts**, TypeScript wins for that extension, including a real video named that way. Use Open With for such a video. A type shared with other movie extensions stays untouched. On Linux an extension-specific MIME rule gives `*.ts` priority. Inspect other files sharing the same registration. `setup openers rollback` preserves later manual changes. Mac recovery restores the sampled application as an explicit default and cannot reconstruct every old role or inheritance rule.

## Acceptance and recovery

Keep a working login and a known-good generation. Try the session in a disposable account first. Confirm login, lock after ten minutes, displays off after fifteen, lock before sleep and wake, then an authorization prompt, file picker, video call and audio. On a Mac review Accessibility, Automation, capture permissions and existing login items. Test new windows with the app closed and already running on another workspace. Move the middle column of a three-column layout away and back. Test docking, resolution, fullscreen and screen sharing. Disable new shortcut owners before restoring old ones. A successful parser or evaluation cannot verify these physical interactions.
