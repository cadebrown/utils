# macOS login applications

Import `./startup { inherit pkgs; apps = [ "AltTab.app" "LinearMouse.app" ]; }` as a Home Manager module. Select only bundles installed through `home.packages` and copied by `targets.darwin.copyApps`; choose signed builds appropriate for the host. Names are exact bundle filenames, not package or bundle identifiers. No package is installed by this module; activation fails before writing if a selected bundle is absent from the combined packages. Empty selections create no agents.

Each selected bundle gets a GUI-domain launch agent that invokes `open` once at load in an Aqua session. It does not monitor or relaunch the app. Home Manager also loads changed agents during activation, which can start a newly selected app immediately; review before switching. Disable the app's own login item to avoid duplicate launch mechanisms.

OmniWM launches in the background with `open -g`. The usual `-j` flag hides the application, including its workspace panels. Other login applications keep their previous background and hidden behavior. If the bar reserves space but shows no windows, open the managed OmniWM app normally and check the [workspace strip](../omni-policy.md).

## Before copying applications

The guard runs before Home Manager writes any files. It takes one snapshot
of executable paths with Darwin `/bin/ps -axww -o comm=`. Arguments stay
out of the snapshot. A helper counts as a running app even if the main
process has exited. Each running outer bundle gets one rsync checksum
comparison against the same relative path in the candidate. This covers
apps in suite folders and apps outside the login list. For example, a
browser and 30 helpers require one comparison.

A changed or removed running app stops activation. Save work, quit the app
normally and retry. An unreadable directory, unusable process snapshot,
failed comparison or symlink in the running app’s destination path also
stops activation. Resolve a `linkApps` migration separately. The guard
never quits apps or changes permissions. It cannot detect processes started
after the snapshot or protect a copy launched from another directory.
App Management checks still apply.

Run `python3 -B desktop/macos/startup/test.py` from the repository root.
It uses disposable folders, synthetic process paths and a fake rsync
to verify the comparison count, exact options and failure behavior.

To stop managing a login item, remove its name and switch; the running app is not closed. To roll back, select the previous Home Manager generation after closing any affected running apps. This module does not reset TCC or grant permissions.
