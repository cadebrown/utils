# OmniWM workstation policy

The workstation renderer targets [OmniWM 0.9.5](https://github.com/OmniNull/OmniWM/blob/v0.9.5/website/src/content/docs/config/settings-reference.md). It uses the theme accent for the focus border and workspace bar, shows app icons in tab rails, and keeps a two-column Niri view with eight-point gaps. Dwindle is available as the alternative layout. The workspace bar reserves space below the menu bar; the native menu bar retains system status.

Focus follows explicit selection rather than the pointer. Pointer crossing between displays remains enabled. Three-finger trackpad scrolling snaps columns; Option-Shift and the mouse wheel also scroll columns. Workspace, overview, move and resize gestures are disabled to avoid overlapping native gestures. Test both devices and macOS gesture ownership before adoption.

OmniWM's clipboard history, window switcher, hidden bar, island and quick terminal are disabled so separate tools can own those functions. The overview remains available. The workstation preset floats common utility windows; consumers can override a bundle's default rule through `rules`. Workspace assignments, application launches and shortcut ownership are supplied by the renderer and consumer, not by this policy.

The policy is emitted as part of a writable settings template; rendering it does not change a running session. Back up existing settings, review the template and test in a disposable account before adoption. Restore the backup with OmniWM closed if needed. These values are version-specific; check the upstream reference and exercise input behavior after an upgrade.

To set a minimum layout size in points, add a rule such as `{ bundleId = "org.example.Editor"; minWidth = 500; minHeight = 320; }`. Either dimension is optional and must be positive. `layout = "float"` can be added to the same rule. A consumer rule replaces the preset rule for that bundle. Supplying the generated app-rule list also replaces OmniWM's built-in app rules, so add any desired minimums explicitly; they are not inherited.
