# Unity Editor on Apple silicon

The default `stable` selection retains Unity 6000.7.1f1. Select `7-beta` for
[Unity 7.0 beta](https://docs.unity.com/en-us/engine/7000.0/manual) 7000.0.0b2,
revision `60b2a45256de`. The Hub is versioned separately. Select the same
editor for application inventory and [studio tools](../../../media/studio/README.md).

```nix
let
  unityChannel = "7-beta";
in {
  options.desktop = { inherit unityChannel; macos.managedApps = true; };
  options.media = { inherit unityChannel; };
}
```

Selection changes the expected version. It does not open a project, install
an editor, activate a license or change Hub's default. Review the target
before authorizing an install.

```sh
workstation-mac-apps json | jq '."unity-editor" | {version, revision, pkg, sha256}'
workstation-mac-apps paths unity-editor
workstation-mac-apps check unity-hub
```

## Choose one installation route

- **Hub.** To keep another editor installed, use the [pinned Hub CLI](https://docs.unity.com/en-us/unity-cli/reference/editor-project-commands).
  For the reviewed beta, the explicit command is
  `unity install 7000.0.0b2 -c 60b2a45256de -a arm64`. Hub owns the download.
  Verify the resulting app separately. If already installed, use
  `unity editors add` with the full path to its `Unity.app`.
- **Standalone package.** Use `workstation-mac-apps fetch unity-editor NEW_DIRECTORY`
  to stage an archive pinned by Nix. Replace `NEW_DIRECTORY` with a fresh
  absolute path. Pass the printed path to
  `workstation-mac-apps installer unity-editor PACKAGE_PATH` to verify the
  exact bytes, publisher and notarization. Installation is a separate step.
  The standalone package installs under `/Applications/Unity` and applies
  recursive ownership and permission changes to that tree. Preserve other
  editors separately first. The standalone receipt version is shared across
  releases, so the receipt alone cannot confirm which editor is present.

Check `workstation-mac-apps check unity-editor` from the regular account
that will run the editor. It verifies the application signature and build,
and rejects two installations of the selected release. After success, use
`unity editors default 7000.0.0b2` only if you want that version as the
Hub default. Recheck with `unity editors default`.

Test upgrades on a copy of a project. Preserve its original files and
matching editor. To revert, reselect the earlier channel, verify its editor
and restore the previous Hub default. Reopening an upgraded project with
an older editor cannot reliably undo a migration.

## Refresh a pin

Consult the [Unity Releases API](https://docs.unity.com/en-us/oas-release/1.0.0)
and filter for the target major, platform, architecture and release stream.
Use the exact version and changeset in `unity-editors.nix`. Check the
package signature, team and notarization independently, calculate SHA-256
from the actual file and verify the embedded application version and
architecture before updating a pin. Review the package scripts again.
Neither the Hub nor the login shell checks for a newer pin at startup
through this module.
