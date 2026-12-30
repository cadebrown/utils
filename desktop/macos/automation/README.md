# Window actions on macOS

The workstation preset packages Hammerspoon and six Raycast Script Commands. It renders `automation.lua`, a small `hammerspoon-init.lua` and the selected script directory under `~/.config/setup/templates`. The [shared guide](../../../docs/desktop.md) shows the full keymap and activation checks.

1. Review an existing Hammerspoon startup file and the location selected by the app. This preset uses `~/.hammerspoon/init.lua`. Use `setup settings diff --app hammerspoon --app omniwm`. Separate custom scripts can load the adapter explicitly. Review the path again on upgrades because packaged command paths include a version.
2. Release any overlapping window-manager, iTerm, Rex, Spotlight and macOS screen-capture shortcuts. Avoid loading the same startup snippet twice. Keep an independent terminal for recovery.
3. Close the applications before the explicit settings update. Review the app's Accessibility and Automation requests individually. Choose Raycast's Script Commands directory using `raycast-commands.txt`. Check each helper manually before enabling login items.
4. Hammerspoon owns right Option plus Return, B, Page Up/Down and shifted Page Up/Down. F12 sends Rex's `client.quick_terminal.toggle` action. Keep the app's own global shortcut clear. Right Option plus P is present only when local clipboard history is selected. The capture adapter supplies Command + Shift + 3, 4 and 5.
5. The display actions require OmniWM IPC. They transfer the pointer proportionally, check the focused window and active destination twice before an intact column transfer, then verify the result. A concurrent change can intervene between observations. Avoid automatic undo. Returning a column can append it at the destination.

Run `lua desktop/macos/automation/test.lua` at the repository root for synthetic checks. These checks use fake displays and command responses. Test new windows with both an existing and a cold instance, keyboard layouts, multiple monitors, fullscreen, and duplicate shortcut ownership on a disposable desktop. Disable the new bindings before restoring the previous shortcut manager.
