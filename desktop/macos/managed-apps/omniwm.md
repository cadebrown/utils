# Upgrading OmniWM and its control client together

[OmniWM 0.9.7](https://github.com/OmniNull/OmniWM/releases/tag/v0.9.7)
changes the IPC protocol. Upgrade the app, `omniwmctl` and the path embedded
in Hammerspoon together. A mismatched client can report a version while
[other requests fail](https://github.com/OmniNull/OmniWM/blob/v0.9.7/website/src/content/docs/reference/cli/overview.md#ipc-protocol).

| Signed release | Build | Minimum macOS | IPC |
| --- | --- | --- | --- |
| [0.9.5](https://github.com/OmniNull/OmniWM/blob/v0.9.5/Sources/OmniWMIPC/IPCModels.swift#L7) | 91 | 26.0 | 25 |
| [0.9.7](https://github.com/OmniNull/OmniWM/blob/v0.9.7/Sources/OmniWMIPC/IPCModels.swift#L7) | 93 | 26.0 | 26 |

Both releases use Developer ID Application **Oliver Nikolic** (`VF8LDJRGFM`).
The app identifier `com.barut.OmniWM`, client identifier `omniwmctl`,
designated requirements and app entitlements match. Verify each permission
after adoption. The Bluetooth description now includes connecting and
disconnecting devices through a widget.

## Build and inspect

From the public repository root on Apple silicon, test a single overlay.
Use the same package set for `desktop/default.nix` and `desktop/session.nix`.

```sh
result=$(nix build --no-link --print-out-paths --impure --expr '
  let pkgs = import (import ./nix/test-nixpkgs.nix) {
    system = "aarch64-darwin";
    overlays = [ (_: prev: {
      omniwm = import ./desktop/macos/managed-apps/omniwm.nix { pkgs = prev; };
    }) ];
  }; in pkgs.omniwm')
bash desktop/macos/managed-apps/test-omniwm.sh "$result"
```

The [package](omniwm.nix) retains the Nixpkgs signed archive extractor and
both executable links. The [stable ZIP](https://api.github.com/repos/OmniNull/OmniWM/releases/tags/v0.9.7)
has SHA-256 `133cce1246ba6253ff3698140a23fd1efb7db480361724136fc9328e1dde7808`.
The [offline check](test-omniwm.sh) verifies both signatures, executable paths,
version, build, source identifier and bundled Luau declarations without
launching either executable. Refresh the checks when the pin changes.

## What changes

- [0.9.6](https://github.com/OmniNull/OmniWM/releases/tag/v0.9.6) adds
  `no_change` for some movement commands. The column-transfer shortcut uses
  `move-column-to-workspace` and still requires an executed response and a
  matching destination. Keep both checks.
- Scrolling over the OmniWM menu icon, shell logo or workspace strip now
  switches workspaces. There is no disable setting in 0.9.7. Command-K
  shows app actions inside Launcher and unified search. Left-side tabs
  remain the default.
- The [Luau declarations](https://github.com/OmniNull/OmniWM/blob/v0.9.7/Sources/OmniWM/Resources/omniwm-config.d.luau)
  add optional settings without removing the previous fields. The display
  folding hooks still use [workspace and monitor events](https://github.com/OmniNull/OmniWM/blob/v0.9.7/website/src/content/docs/config/init-luau.md#workspace-actions).
  Leave External Claims off unless the automation is updated to account for
  claimed displays in [display queries](https://github.com/OmniNull/OmniWM/blob/v0.9.7/website/src/content/docs/reference/cli/queries.md#external-claims).
- Keep `general.ipcEnabled = true` for the local shortcuts. IPC trusts
  processes running under the same user. Keep `general.updateChecksEnabled = false`
  for [deliberate upgrades](https://github.com/OmniNull/OmniWM/blob/v0.9.7/Sources/OmniWM/App/UpdateCoordinator.swift#L243).

## Handoff and rollback

Preserve the earlier generation and writable OmniWM and Hammerspoon files.
Review `setup settings diff --app omniwm` and
`setup settings diff --app hammerspoon` against the new templates. The
[upstream Nix guide](https://github.com/OmniNull/OmniWM/blob/v0.9.7/website/src/content/docs/guides/install.md#nix)
explains why a read-only settings file cannot save changes. Keep one login
owner and avoid a second Home Manager launch agent. Keep the Nix client on
PATH. The app’s **Install CLI to PATH** action would create a separate link.

For an approved switch, quit the previous manager before replacing the
managed copy. Adopt the matching Hammerspoon configuration, start the new
manager and reload Hammerspoon. Check display queries and keyboard focus
before testing a column transfer with disposable windows. Test scrolling
and reconnecting displays separately. If the handoff fails, restore the
earlier app, client and writable settings together before resuming shortcuts.
