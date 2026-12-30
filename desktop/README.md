# Desktop shortcuts and settings

Try `just keys 'workspace 7'` from the repository root. The CLI reads the bundled shortcuts without connecting to a display. For a searchable comparison, run `just keys --html > keys.html` and open the file locally. It runs offline.

The [complete preset](../docs/desktop.md) layers `workstation-bindings.json` over the portable and Rex examples. Use `just keys --workstation` for that catalog. It includes explicitly selected history and a single shortcut owner for each action.

## Change a shortcut once

[bindings.json](bindings.json) pairs native actions by intent. The Nix renderer generates [niri](niri.kdl), [OmniWM](settings.luau) and a profile-specific guide. These standalone files also work without a Nix installation. The keyboard guide includes the full catalog by default. Use `setup keys --from ~/.config/setup/keys.json` to inspect the selection emitted by Home Manager. This describes the requested configuration. A desktop application may have other active choices.

From the repository root, edit a row by action and regenerate the examples. Keep optional clipboard history disabled in the default example.

```sh
just desktop-render
just desktop-check
python3 desktop/test.py
```

The renderer rejects duplicate shortcuts and OmniWM actions. A Linux action can have several chords. An OmniWM action has one binding. Linux workspace numbers start at 1 and OmniWM's action suffixes start at 0. Bare layout preferences live in `layout.kdl` and `layout.luau`.

## macOS

The optional `rexFirst = true` preset uses [rex-bindings.json](rex-bindings.json) to open Rex on Right Option+Return and Ghostty on Right Option+Shift+Return. Choose `options.remote.rex.enable = true;` separately to install Rex. Run `just keys --rex terminal` to see the result. Set `interactiveShell = "zsh";` to launch a login Zsh from Ghostty or Foot. Neither option changes the account shell.

The default profile selects OmniWM and Ghostty. The supplied right Option shortcuts open Ghostty, Safari and Finder through native [application actions](https://github.com/OmniNull/OmniWM/blob/v0.9.5/Sources/OmniWM/Core/Input/ActionCatalog%2BApp.swift). Left Option stays available for text entry and Ghostty Meta sequences. Previous versions supplied a Hammerspoon launch hook. If you use that hook already, retire the overlapping bindings before trying the new ones. Keep unrelated automation intact.

OmniWM rewrites its settings. Save a copy of your current file and review `~/.config/setup/templates/omniwm-settings.luau` against `~/.config/omniwm/settings.luau`. Use a disposable account for the first trial. Keep the destination writable. Reconcile existing settings first, as [an explicit hotkey list replaces earlier bindings](https://github.com/OmniNull/OmniWM/blob/v0.9.5/website/src/content/docs/config/settings-reference.md#hotkeys). Layout undo and redo use right Option, so the manager need not take the general Option-Command combinations. Check the actual desktop after reloading. Restore the saved settings to undo.

Choose a different installed application using its bundle ID. Changing a bundle ID does not install that application.

```nix
{
  options.desktop = {
    browserBundle = "org.mozilla.firefox";
    sections = [ "baseline" "finder-navigation" ];
    macos.ghostty = true;
  };
}
```

Use [macOS preference sections](darwin.md) to test Finder's path bar in isolation. The default baseline is broad. [Mac apps and folders](macos/README.md) covers Ghostty, optional LinearMouse settings, a Finder favorites checklist and an optional screenshot folder. Enabling a settings section does not grant permissions or switch your computer.

## Linux

Super is the modifier in a normal niri session. Use `niri validate -c desktop/niri.kdl` before first use. The profile includes foot, Firefox, fuzzel, yazi, tmux, mako, swaylock, clipboard tools and media controls. Shift+Return with Super opens a terminal attached to the named tmux session main. Super+Backslash and Super+Tab both revisit the last workspace. Super+Shift+S and Print open interactive capture.

The default profile starts mako. Clipboard history is opt-in with `options.desktop.clipboardHistory = true`. This adds watchers for text and images and enables Super+P. The packaged picker waits for a successful selection and decode before replacing the clipboard. It buffers the encoded selection in memory. Persistent history can retain sensitive copies. Disabling the watchers stops future collection after a session restart. Previously stored entries need their own removal decision.

## First-use checks

- Focus adjacent columns, stack two windows, switch tabs and move a column to workspace 7. Horizontal focus within a stack can differ between the two desktops.
- Check previous and next display on a second monitor. The complete Mac preset uses the automation adapter for whole columns. The basic preset has native focus only.
- Verify left Option typing, selection in a terminal, a remote shell and screen locking. Check that undo in a text editor still reaches the editor.
- Check the old preferences, current configuration ownership and backup path before activation. A successful parser check does not establish a working graphical session.
