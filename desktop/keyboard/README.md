# Q12 Max Southpaw

The workstation includes a [Keychron Q12 Max ANSI Knob](https://github.com/Keychron/qmk_firmware/blob/790824a57786530dcc378fc2f12b4a8e5b8347dc/keyboards/keychron/q12_max/via_json/q12_max_ansi_knob.json) layout under `~/.config/setup/keyboards/q12-max-southpaw.json`. This is the original keymap backup. The board definition is a separate file. No firmware or device changes are part of activation.

| Property | Value |
| --- | --- |
| USB vendor and product | `3434:08c3` |
| Backup format | Keychron Launcher 1.0.0 |
| Layers | 0 through 3, 103 assigned positions each |
| Encoder on layers 0 and 2 | Counterclockwise decreases volume, clockwise increases volume |
| Encoder on layers 1 and 3 | Counterclockwise dims the keyboard lights, clockwise brightens them |

The device matrix is six rows by nineteen columns. Each layer in the backup has all 114 positions plus 12 zero-valued padding records. Preserve the padding and original metadata. The backup contains no macro text or device serial numbers.

## Restore one board

1. Confirm the model, ANSI physical layout and USB vendor and product. On macOS run `python3 ~/.config/setup/keyboards/check.py` while connected by USB. It checks identifiers without reading key events or modifying the board. Stop on any mismatch, including other Q12 variants.
2. Use the [manufacturer's configurator](https://launcher.keychron.com/) and export the board's current keymap to a separate private file before changing anything.
3. With the matching keyboard selected, use the keymap backup import facility. Do not load the backup as a hardware definition. If the application rejects the format, stop and keep the current keymap.
4. Check both OS modes, their function layers, the left-hand keypad, the knob press and both rotation directions. Re-export the result and compare key codes, layers and knob entries. Restore the private export if needed.

For a different layout, override the keyboard files in your own Home Manager configuration using `workstation.excludedFiles`. Keep any macros that contain personal text private.
