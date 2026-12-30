# Explicit macOS capture

This optional package invokes the macOS `screencapture` tool on demand. It does
not watch a directory or process existing files. Create an existing writable
`~/Pictures/Screenshots` folder first, with no symbolic links in its path. Import
`default.nix` and select its package explicitly; `directory` may instead be an
absolute path or another `~/` path. Nothing activates a shortcut or changes a
macOS preference.

```sh
workstation-capture display    # main display
workstation-capture selection  # drag a region; Space selects a window
workstation-capture record     # native interactive video interface
```

Stop recording using the macOS menu-bar stop control. Escape cancels an
interactive selection. The result is named `shot_YYYYMMDD_HHMMSS.png` or
`rec_YYYYMMDD_HHMMSS.mov` in local time; `_1`, `_2`, and so on avoid collisions.
Stills are copied to the pasteboard in their original format after the file is
saved; recordings are never copied. Add `--format jpg` or `--format tiff`
before the action to select another image format. Clipboard copy replaces its
previous contents. Holding Control during native selection can direct the
capture to the system clipboard instead of a file; do not hold it for this
workflow. On save or copy failure, the command reports the error and retains a
private temporary capture for recovery. Remove that temporary directory after
recovering the capture.

These commands are distinct from Apple's built-in shortcuts. A shortcut manager
can bind the commands deliberately after its existing bindings are reviewed.
Apple's [capture guide](https://support.apple.com/guide/mac-help/mh26782/mac)
describes its shortcuts and their separate clipboard destination. No stable,
documented identity/completion contract for identifying every new native
shortcut capture from folder metadata was established, so this package does
not infer captures from names, Spotlight metadata, or a folder scan. The
`screencapture(1)` manual describes the direct tool and its interactive modes.
The screen-recording UI, permissions, and multi-display behavior require real
Mac validation; `display` deliberately captures only the main display.

For a standalone build and synthetic checks on macOS with Swift and AppKit:

```sh
swiftc -parse-as-library Capture.swift -o workstation-capture
swiftc -parse-as-library -D TESTING Capture.swift Test.swift -o capture-test
./capture-test
./workstation-capture --directory "$HOME/Pictures/Screenshots" selection
```

The fixture test uses a mock pasteboard and temporary files. It does not capture
a screen or interact with the real clipboard. The destination writer refuses
symlinked path components and uses exclusive creation; a failed write can leave
an incomplete newly created file, which is reported. For very long recordings,
the capture is mapped into the process while it is saved, so available address
space and disk space limit the result.
