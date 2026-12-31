# Cursor for macOS

`import ./cursor.nix { inherit pkgs; }` selects the Apple silicon editor at version 3.37.9. It overrides the pinned nixpkgs `code-cursor` source with a fixed vendor image. Consumers must allow the unfree `cursor` package. The editor and its bundled `cursor` command have one Nix owner. The standalone agent CLI has a separate release cycle.

The vendor [renamed Cursor to Grok Build](https://forum.cursor.com/t/cursor-is-now-grok-build/179623/1). On 31 December 2026 UTC, the [stable Apple silicon feed](https://api2.cursor.sh/updates/api/download/stable/darwin-arm64/cursor) identified [this DMG](https://downloads.cursor.com/production/7dd8d6c50e5b31703f6680c0f888041fe403ee92/darwin/arm64/GrokBuild-darwin-arm64.dmg). Its signed `Grok Build.app` still contains `Contents/MacOS/Cursor`, bundle ID `com.todesktop.230313mzl4w4u92` and developer team `VDXQ22DGB9`. The nixpkgs builder preserves the established `Applications/Cursor.app` output.

## Check a release

Compare the feed’s version, commit and download URL with the pin. Verify the DMG digest and mount it read-only. From the repository root, set `$mount` to the mounted directory and `$out` to the built Nix output. Check both copies before adoption.

```sh
bash desktop/macos/managed-apps/test-cursor.sh "$mount/Grok Build.app" 3.37.9
bash desktop/macos/managed-apps/test-cursor.sh "$out/Applications/Cursor.app" 3.37.9
test "$out/bin/cursor" -ef "$out/Applications/Cursor.app/Contents/Resources/app/bin/cursor"
```

The check reads the signed app and validates its identity, architecture, nested signatures, version and executable layout. It never runs the editor or its CLI. Treat any publisher change as a separate review.

A successful build does not establish that the application runs, that existing state migrates safely, or that the updater will work in a Nix-managed installation. Review the running editor, its data and update behavior before switching, and retain a recovery path to the earlier installation.
