# Rex native preferences

Both Mac presets, `rexFirst` and `nativeRex`, start Rex terminal text at 28 pt. Set `options.desktop.rexFontPointSize = 18;` to change Rex alone. This is a Mac client preference for local and remote terminals, including the F12 quick terminal. Individual panes can have a temporary zoom. The sidebar has its own text size.

The separate `nativeRex` option also selects the font family, quick-terminal preferences, activity notifications, developer mode and remote control. Only select it when the client should accept remote-control actions. The updater is managed separately by `updates.nix`.

## Verify the running client

The native keys were checked against Rex 1.0.2. Verify them again after upgrades. A macOS preferences comparison checks stored values. Rex can keep its own running state until the app reloads or the user changes the setting in [Settings → Interface](https://www.superlogical.com/rex/docs/reference/mac-settings).

Check **Left** for the toolbar, **Always show** for the toolbar and pane headers, **Compact** for panes and **Preserve width** for sidebar resizing. Inactive text should stay at 100%. Highlight active pane edges without a transition. Keep host IDs, saved layouts, open tabs and session data local.

For an already connected Mac app with remote control enabled, select its exact client ID from `rex client list --json`. Check the available action names with `rex -C "$client" actions`. With `client` set to that local app, these explicit values refresh the visible layout without toggling it on each run.

```sh
rex --autostart=false -C "$client" do client.setting.interface.toolbar.layout value=left
rex --autostart=false -C "$client" do client.setting.interface.toolbar.auto_hide_toolbar value=always_show
rex --autostart=false -C "$client" do client.setting.interface.window.window_width value=true
rex --autostart=false -C "$client" do client.setting.interface.panes.density value=compact
rex --autostart=false -C "$client" do client.setting.interface.panes.headers value=always_show
rex --autostart=false -C "$client" do client.setting.interface.active_panes.active_border value=true
rex --autostart=false -C "$client" do client.setting.interface.active_panes.active_border_animation value=off
rex --autostart=false -C "$client" do client.setting.terminal.typography.size value=28
```

With the full native preset, check dark appearance, the selected monospace font, copy on selection and left Option sending Alt. Verify the configured text size in a new pane and the F12 terminal. Use Settings → Terminal → Typography when client control is unavailable.

## Remaining manual settings

Set **This Mac** and record **F12** under Settings → Interface → Quick Terminal. Release any competing F12 bindings and reload Hammerspoon first. The native profile selects the active window’s display, top pin, full height, compact density, custom styling, theme transparency and dismissal when focus moves elsewhere. The native overlay keeps its own session alive while hidden. This prevents a full-height panel from covering the app receiving input. Verify full width and the desired theme in the app. Keep the host identifier, shortcut encoding, saved frames, tabs and sessions local.

Press F12, type a few characters at an idle prompt without clicking, erase them and press F12 again. Verify focus returns to your previous window. Opening a full-screen panel alone does not establish keyboard focus.

Rex uses the account login shell by default; select Zsh in Settings → Terminal → Shell if needed, then check a local terminal. Remote shells follow the remote account. Do not auto-start tmux inside Rex: Rex owns its sessions. Connect with direct SSH host names as described in [the Rex guide](../../remote/rex/README.md); this profile creates no saved host records. Theme, quick-terminal behavior, font availability, shell and remote connections require an interactive check after adoption. See [Rex Mac settings](https://www.superlogical.com/rex/docs/reference/mac-settings) for the vendor's current UI. The Linux server does not implement this Mac UI preference domain.

Before applying, back up the current per-user `com.superlogical.rex` domain and preview the proposed keys. In a disposable account, apply the selected keys twice, confirm unrelated values remain intact, open Rex and check the controls above. To recover, restore the previous values for these keys or remove keys that were absent, then restart Rex; also remove the profile from the consumer so it is not reapplied. No interactive application or recovery check has been performed by this module's evaluation test.
