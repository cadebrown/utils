# Grok Build editor for macOS

`import ./cursor.nix { inherit pkgs; }` selects the Apple silicon editor at version 3.37.9. It overrides the pinned nixpkgs `code-cursor` source with a fixed vendor image. Consumers must allow the unfree `cursor` package. The editor and its bundled `grok-build` launcher have one Nix owner. Existing scripts can still use `cursor`. The standalone agent CLI has a separate release cycle.

The vendor [renamed Cursor to Grok Build](https://forum.cursor.com/t/cursor-is-now-grok-build/179623/1). On 31 December 2026 UTC, the [stable Apple silicon feed](https://api2.cursor.sh/updates/api/download/stable/darwin-arm64/cursor) identified [this DMG](https://downloads.cursor.com/production/7dd8d6c50e5b31703f6680c0f888041fe403ee92/darwin/arm64/GrokBuild-darwin-arm64.dmg). Its signed `Grok Build.app` still contains `Contents/MacOS/Cursor`, bundle ID `com.todesktop.230313mzl4w4u92` and developer team `VDXQ22DGB9`. The package installs the signed bundle as `Applications/Grok Build.app`. Its editor launcher `grok-build` and the legacy name `cursor` resolve to one executable. The [terminal client](../../../harnesses/packages/README.md#editor-clients) uses `grok` with its own account and settings.

Before activation, close the previous editor normally. Verify the signed identity and path of any existing `Cursor.app` and `Grok Build.app`. Keep unmanaged copies for review outside launcher search paths. After switching, check that only one managed bundle appears and both command names resolve to it. Update shortcuts that used the absolute app path. Retain the existing `Library/Application Support/Cursor` and `.cursor` data directories. To undo the path change, switch back to the previous generation.

## Check a release

Compare the feed’s version, commit and download URL with the pin. Verify the DMG digest and mount it read-only. From the repository root, set `$mount` to the mounted directory and `$out` to the built Nix output. Check both copies before adoption.

```sh
bash desktop/macos/managed-apps/test-cursor.sh "$mount/Grok Build.app" 3.37.9
bash desktop/macos/managed-apps/test-cursor.sh "$out/Applications/Grok Build.app" 3.37.9
test "$out/bin/grok-build" -ef "$out/Applications/Grok Build.app/Contents/Resources/app/bin/grok-build"
test "$out/bin/cursor" -ef "$out/bin/grok-build"
test ! -e "$out/Applications/Cursor.app"
```

The check reads the signed app and validates its identity, architecture, nested signatures, version and executable layout. It never runs the editor or its CLI. Treat any publisher change as a separate review.

A successful build does not establish that the application runs, that existing state migrates safely, or that the updater will work in a Nix-managed installation. Review the running editor, its data and update behavior before switching, and retain a recovery path to the earlier installation.
