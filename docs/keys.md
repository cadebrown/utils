# Find a desktop shortcut

Run `just keys 'workspace 7'` from the repository root to see the two relevant actions. Add Shift to take the column with you.

| Action | macOS | Linux |
| --- | --- | --- |
| Focus workspace 7 | Right Option + 7 | Super + 7 |
| Move column to workspace 7 | Right Option + Shift + 7 | Super + Shift + 7 |
| Return to the last workspace | Right Option + Backslash | Super + Backslash or Super + Tab |
| Focus the next display | Right Option + Page Down | Super + Page Down |
| Cycle widths backward | Right Option + Shift + R | Super + Shift + R |
| Center visible columns | Right Option + Shift + C | Super + Shift + C |

For the [Rex preset](sessions.md), use `just keys --rex terminal`. Right Option+Return opens Rex and Right Option+Shift+Return opens Ghostty. Linux keeps the existing Foot and tmux shortcuts.

## Explore the full reference

```sh
just keys --html > keys.html
just keys --platform linux 'capture'
just keys --json
```

Open the exported HTML locally. Search by action or chord and compare both platforms side by side. The guide makes no network requests. A missing binding means the profile supplies no shortcut for that platform. Your OS may provide its own.

For a rendered selection, run `setup keys --from ~/.config/setup/keys.json --html > selected.html`. The ordinary guide includes opt-in actions, while the selected guide reflects enabled settings. Check active keyboard behavior after application. A local desktop can intercept a key before a remote shell, editor or multiplexer can see it.

![Desktop shortcut search with separate macOS and Linux columns](review/desktop-keys.png)

[Phone layout](review/mobile-keys.png)

## Design rules

Use one primary modifier for the desktop and leave ordinary application shortcuts alone. Reserve left Option on macOS for text and terminal Meta. Arrows focus, Shift moves a column and Control with vertical arrows reorders a window in its stack. Both systems walk through stacked windows before crossing into the next column. See the [workstation preset](desktop.md) for new windows, displays and the F12 terminal.

The repository's `desktop/bindings.json` drives both native files and the searchable catalog. Regenerate the examples with the commands in `desktop/README.md`. Test a keyboard-only session, an ordinary application, hot-plugging a display and a remote shell before adopting changes. Keep local overrides and hardware identities in the consumer.
