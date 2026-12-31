# Save and copy a macOS screenshot

Select the workstation preset, or import the package in `default.nix` and use
it directly. The preset creates `~/Pictures/Screenshots` and stages the
[Hammerspoon adapter](../automation/README.md). The standalone command requires
an existing writable folder. Set `directory` to an absolute path or a path
starting with `~/`. The writer refuses symbolic links in the destination.

| Shortcut in the preset | Command | Result |
| --- | --- | --- |
| Command + Shift + 3 | `workstation-capture --all-displays display` | One PNG per active display, with all images copied together in capture order. |
| Command + Shift + 4 | `workstation-capture selection` | Drag a region or use Space to select a window. Save and copy the still. |
| Command + Shift + 5 | `workstation-capture record` | Open the recording interface. Save video to disk only. If the toolbar returns a still instead, save and copy it. |
| None | `workstation-capture display` | Save and copy the main display only. |

Use `--format jpg` or `--format tiff` before the action to choose a different
still format. File names use local time, for example `shot_20260102_030405.png`
or `rec_20260102_030405.mov`. A numbered suffix protects previous captures
and distinguishes displays. Choose Stop in the menu bar to finish recording.
Escape cancels an interactive selection. Use the plain shortcut for file and
clipboard together. Holding Control during selection can send the image
directly to the system clipboard. Other apps' shortcuts and screenshots
taken outside this adapter have their own destination settings.

## Paste and recovery

The command writes each output as a new file with mode 0600. Before publishing
to the local clipboard, it prepares PNG and TIFF representations for each
image. JPEG output also includes the original JPEG data. Some apps paste
only the first image. The files remain available even if an app ignores
the additional displays. The optional [local history](../../clipboard/mac/README.md)
has its own storage limits. Pause history before capturing sensitive content.

The command reads the pasteboard change counter before the capture and checks
it again immediately before publishing. If another copy arrived in the meantime,
the newer copy wins and the image remains on disk. This is a best-effort check,
since AppKit cannot atomically compare and replace the general pasteboard.

| Exit | Meaning |
| --- | --- |
| 0 | Capture completed, or the native interaction returned successfully without a file. |
| 1 | Invalid arguments, capture error or unexpected output. Check Screen Recording for the launching application. |
| 2 | Files saved. Something else changed the clipboard. |
| 3 | Files saved. The system rejected the clipboard write. |
| 4 | Check the output folder, symbolic links, write permissions and free space. |

The helper only inspects its own private, per-invocation temporary directory.
On a failed capture or save with recoverable output, the CLI reports its
temporary path. Move the needed files out and remove the temporary copy
afterwards. A failed write can leave a partial file under its new name.
There is no monitoring of the screenshots folder.

## Verify without capturing a real screen

On macOS with Swift and AppKit, run these checks from the directory containing this README.

```sh
swiftc -parse-as-library Capture.swift -o workstation-capture
swiftc -parse-as-library -D TESTING Capture.swift Test.swift -o capture-test
./capture-test
swiftc -parse-as-library -D TESTING -D PRIVATE_PASTEBOARD Capture.swift Test.swift -o named-board-test
./named-board-test
```

The first fixture uses a mock writer. The optional second fixture also checks
a uniquely named AppKit pasteboard which it releases after the test. Neither
uses the general pasteboard, a real capture or a live application. For a manual
check use a blank desktop and a disposable document. Try each shortcut,
confirm that the still pastes as an image, verify every saved file, and
try cancelling a selection. Check each attached display and the recording
toolbar on the target OS. See [Apple’s screenshot guide](https://support.apple.com/en-us/102646)
and the local `screencapture(1)` manual.
