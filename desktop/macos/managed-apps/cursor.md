# Cursor for macOS

`import ./cursor.nix { inherit pkgs; }` returns an Apple Silicon derivation of the editor at version 3.36.19. It narrowly overrides the pinned nixpkgs `code-cursor` package with an exact vendor disk image, its hash and source directory; the existing Nix app and `cursor` CLI paths are retained. Cursor is proprietary, so consumers must allow the unfree `cursor` package. This expression does not install or activate it.

The vendor's [stable Apple Silicon feed](https://api2.cursor.sh/updates/api/download/stable/darwin-arm64/cursor) identified this release and artifact when pinned. The vendor [renamed Cursor to Grok Build](https://forum.cursor.com/t/cursor-is-now-grok-build/179623/1); the image now contains `Grok Build.app` while its bundle metadata still identifies Cursor. Check the feed, bundle version, architecture, signature and CLI layout when refreshing the pin. The hash fixes the downloaded bytes; it is not proof of the publisher's identity.

A successful build does not establish that the application runs, that existing state migrates safely, or that the updater will work in a Nix-managed installation. Review the running editor, its data and update behavior before switching, and retain a recovery path to the earlier installation.
