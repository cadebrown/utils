# OmniWM workstation policy

The workstation renderer targets [OmniWM 0.9.7](https://github.com/OmniNull/OmniWM/blob/v0.9.7/website/src/content/docs/config/settings-reference.md). It uses the theme accent for the focus border and workspace bar, shows app icons in tab rails, and keeps a two-column Niri view with eight-point gaps. Dwindle is available as the alternative layout.

The native menu bar shows system status. The 28-point strip below it underlines the active workspace and keeps all workspace numbers visible. Each tiled window gets an icon, including on inactive workspaces. [Column groups](https://omniwm.app/features/workspace-bar/) outline windows that share a stacked or tabbed column.

In the [user shell file](https://omniwm.app/omnishell/configuration/profiles-palettes/), the widget lists, `widgets.workspaces` and bar presentation belong under `profiles.default`. Top-level lists cause OmniWM to fall back to the bundled layout, which can overlap the menu bar even when the workspace bar reports that it is visible.

Run `omniwmctl query shell-widgets --format json` and check for an empty problems list and the workspaces widget in the leading section. Then run `omniwmctl query workspace-bar --format json` and check the height and window list on each display. The query can include private window details, so keep its output local.

Check the actual panels with `omniwmctl query displays --fields bar-frames,reserved-insets --format json`. A visible workspace bar should have a frame on each enabled display. An empty frame list alongside a reserved inset can mean the application is hidden. The [login agent](startup/README.md) starts OmniWM in the background and leaves its panels visible.

Focus follows explicit selection rather than the pointer. Pointer crossing between displays remains enabled. Three-finger trackpad scrolling snaps columns; Option-Shift and the mouse wheel also scroll columns. Workspace, overview, move and resize gestures are disabled to avoid overlapping native gestures. Test both devices and macOS gesture ownership before adoption.

OmniWM's clipboard history, window switcher, hidden bar, island and quick terminal are disabled so separate tools can own those functions. The overview remains available. The workstation preset floats common utility windows; consumers can override a bundle's default rule through `rules`. Workspace assignments, application launches and shortcut ownership are supplied by the renderer and consumer, not by this policy.

The policy is emitted as part of a writable settings template; rendering it does not change a running session. Back up existing settings, review the template and test in a disposable account before adoption. Restore the backup with OmniWM closed if needed. These values are version-specific; check the upstream reference and exercise input behavior after an upgrade.

To set a minimum layout size in points, add a rule such as `{ bundleId = "org.example.Editor"; minWidth = 500; minHeight = 320; }`. Either dimension is optional and must be positive. `layout = "float"` can be added to the same rule. A consumer rule replaces the preset rule for that bundle. Supplying the generated app-rule list also replaces OmniWM's built-in app rules, so add any desired minimums explicitly; they are not inherited.

## Display routing

Set `options.desktop.macos.displayArrangements` in a private workstation
profile. Use the arrangement ID and monitor rows from OmniWM Settings →
Displays. Preserve the ID across edits. Each grid cell and display must
be unique within an arrangement. This synthetic example places a panel
to the left of the laptop.

```nix
displayArrangements = [{
  id = "aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee";
  monitors = [
    {
      monitorName = "Panel";
      monitorDisplayUUID = "12345678-1234-1234-1234-123456789abc";
      gridColumn = 0;
      gridRow = 0;
    }
    { monitorName = "Laptop"; gridColumn = 1; gridRow = 0; }
  ];
}];
```

[OmniWM routing](https://github.com/OmniNull/OmniWM/blob/v0.9.5/website/src/content/docs/config/settings-reference.md#routing)
prefers an exact connected set, then the smallest saved grid containing
all connected displays. A missing match falls back to macOS. A display
UUID is preferable to a numeric `monitorDisplayId` or name. These values
are readable by local users of the Nix store. The grid leaves physical
macOS display placement and numbered workspace assignments unchanged.
Omitting the option keeps the original template. Review the whole file
with `setup settings diff --app omniwm` and test both directions across
each edge after adoption.
