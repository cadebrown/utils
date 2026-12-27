# Desktop starter

This profile supplies a niri configuration on Linux and an OmniWM template on macOS. Both use scrolling columns, arrow-key focus, Shift+arrows to move columns, numbered workspaces, brackets to join or split columns, and similar width, fullscreen and floating controls. Super is Mod on Linux; right Option is Mod on macOS. The actions are not exact equivalents. `Mod+Shift+/` lists Linux shortcuts.

Import `default.nix` with `{ inherit pkgs; }`. It returns `packages`, home-relative `files`, and `darwinDefaults` for optional use as nix-darwin `system.defaults`. It never installs or applies anything. Merge only the desired attributes in your own configuration. Back up existing files first. On macOS copy `.config/setup/templates/omniwm-settings.luau` to the writable runtime path `.config/omniwm/settings.luau`; OmniWM edits its settings and cannot reliably save to a Nix store symlink. OmniWM is packaged. Install Hammerspoon separately if desired. The supplied Hammerspoon file uses right Option+Return to open or focus Terminal and right Option+B for Safari; adjust the application names. Hammerspoon requires Accessibility and Input Monitoring permissions. It does not create a new window when the app is already open.

On Linux the profile provides foot, fuzzel, Firefox, yazi, cliphist, wl-clipboard, mako, swaylock, WirePlumber and playerctl alongside niri. Mod+Return opens a terminal, Mod+Space opens the launcher, Mod+B opens the browser, Mod+E opens files in yazi, Mod+P selects clipboard history when enabled, Mod+N dismisses a notification, and Mod+Escape locks. Audio keys use PipeWire/WirePlumber; playback keys use MPRIS. The configuration starts mako and text/image clipboard watchers with the session. Clipboard history persists locally, including sensitive copied data; run `cliphist wipe` to clear it, or remove the watchers and Mod+P binding. These shortcuts assume a working Wayland, audio and notification session and may conflict with other services already started by it.

The macOS defaults cover text correction, keyboard repeat, dark appearance, Dock, Finder, screenshots, clock, Activity Monitor, Spaces and the system window manager. They affect user preferences and may require app restarts or logout. Restore prior preferences from a backup or System Settings; removing a Nix declaration alone may not undo every preference. Edit the files to change or remove bindings and review collisions with system and app shortcuts.

## Coverage and differences

| Behavior | This starter | Remaining choice or difference |
| --- | --- | --- |
| Window focus, move, workspaces, sizes and floating | Both configurations | Platform actions and modifiers differ; OmniWM has some additional actions. |
| Launch terminal, browser, file manager and palette | Linux shortcuts; optional macOS Hammerspoon launch/focus | The macOS launcher does not force a new window or configure a palette. |
| Clipboard, notifications, lock and media | Linux shortcuts; notification daemon starts in the session | No macOS clipboard or notification automation. |
| macOS screenshot preferences | PNG, no shadow or thumbnail | No directory creation, renaming, clipboard copy or file watcher. |
| macOS system preferences | Common keyboard, visual, Dock, Finder, clock and system tiling choices | App-specific preferences, custom Finder columns, per-app rules and access policy are left to consumers. |
| Displays and workspaces | Niri uses compositor defaults; OmniWM has no display assignments | No monitor-specific configuration, display-navigation helper or return-to-previous-column helper. |

Validate Linux with `niri validate -c path/to/niri.kdl` before use. Test the macOS file against the installed OmniWM version in a disposable account before replacing a working configuration; defaults and schema can change between versions. Neither profile configures login or installs macOS applications.


Clipboard persistence is opt-in. The Nix module drops the clipboard watchers and picker by default. Use `options.desktop.clipboardHistory = true;` only after considering the retention of copied passwords and private images. The raw example KDL includes these lines.
