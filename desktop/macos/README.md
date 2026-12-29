# Mac apps and folders

The desktop profile includes Ghostty and a Finder checklist. The following example also opts into a mouse preset and a screenshot folder.

```nix
{
  options.desktop.macos = {
    ghostty = true;
    linearMouse = true;
    finderFavorites = [ "~/Downloads" "/Applications" "~/Pictures/Captures" ];
    screenshotDirectory = "~/Pictures/Captures";
  };
}
```

Pass these options to `mkProfile`. With Home Manager they go under `workstation.profile.options.desktop.macos`. The profile returns packages, home files and a separate `darwinDefaults` attribute. The two preferences below take effect only if your nix-darwin configuration adopts them through `system.defaults`. Review them before switching. Use folder strings starting with `/` or `~/` and keep sensitive names out of Nix inputs.

## Ghostty

The profile selects `ghostty-bin` and `ubuntu-classic`, which [includes Ubuntu Mono](https://packages.ubuntu.com/noble/all/fonts-ubuntu-classic/filelist). [config.ghostty](config.ghostty) sets 14-point text, uses left Option for Alt, and leaves right Option available to the window manager. Fullscreen stays in the current Space. Shift-drag selects terminal text even in mouse-aware tools. Copy explicitly with Command-C. Scrollback is capped at 50,000 lines and 50 million bytes. Reads from the system clipboard require permission. An explicit desktop `interactiveShell` sets the command and shell integration. Update Ghostty through the package profile because the config disables its own updater.

The managed file is `~/.config/ghostty/config.ghostty`. Check [Ghostty’s load order](https://ghostty.org/docs/config#file-location) if changes appear ineffective. A custom XDG directory can redirect the lookup, and files in `~/Library/Application Support/com.mitchellh.ghostty/` can override it. Use `ghostty +show-config --changes-only` to inspect active values and `ghostty +list-fonts` to check font visibility. If Ubuntu Mono is missing, register the font through your Mac’s font manager. Set `ghostty = false` to leave the terminal and its config to another manager. Restore your previous config before reloading with Command-Shift-comma.

## Mouse and trackpad

`linearMouse = true` adds `~/.config/setup/templates/linearmouse.json` and proposes natural scrolling for macOS. The system setting affects **both devices** until [LinearMouse](https://linearmouse.app/) is running with the [mouse-only template](linearmouse.json). Its vertical wheel direction then reverses, each notch scrolls 30 pixels, and mouse pointer acceleration is off. The template leaves trackpad gestures and horizontal scrolling alone.

Install the app separately. Back up the [writable configuration](https://github.com/linearmouse/linearmouse/blob/v0.13.0/Documentation/Configuration.md), normally `~/Library/Application Support/linearmouse/linearmouse.json`. Quit the app and merge the example scheme into that file, preserving other device rules. Keep the file writable. Test the wheel and trackpad separately. To revert, restore the backup and the previous Natural scrolling setting in System Settings.

## Finder and screenshots

`~/.config/setup/templates/finder-favorites.txt` lists Downloads, Documents and Applications by default. Set `finderFavorites = []` to omit it. Drag missing folders into [Finder’s Favorites section](https://support.apple.com/guide/mac-help/mchl83c9e8b8/mac) in the listed order. The plan never edits the sidebar, removes existing entries or creates folders. Undo additions by removing just those aliases from the sidebar.

`screenshotDirectory` defaults to `null`, preserving the existing destination. Choose an existing writable folder before enabling it. The preference sets the screenshot target to a file and supplies the folder. It adds no watcher, renaming rule or clipboard action. To check or restore the previous destination, press Shift-Command-5 and open [Options → Save to](https://support.apple.com/guide/mac-help/mh26782/mac). Remove the override from your profile as well so a future switch keeps your choice.

## Preview without activation

Run these checks from the repository root. The first checks opt-ins, exclusions and invalid input with synthetic package names. The second uses an installed Ghostty CLI to parse the example without opening a window.

```sh
nix eval --json --file ./desktop/macos/test.nix
ghostty +validate-config --config-file="$PWD/desktop/macos/config.ghostty"
```
