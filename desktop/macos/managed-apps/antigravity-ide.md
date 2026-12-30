# Antigravity IDE for macOS

`import ./antigravity-ide.nix { inherit pkgs; }` returns Google's signed Antigravity IDE 2.10.0 Apple Silicon app and its bundled `antigravity-ide` command. The exact stable vendor ZIP and hash match the pinned nixpkgs source; the app is copied intact instead of being transformed by the generic editor builder. The proprietary package requires allowing `antigravity-ide` as unfree.

The [vendor download page](https://antigravity.google/download#antigravity-ide) provides release and licensing information. Version changes require checking the artifact, app version, architecture, signature, and command layout again. This package does not configure update behavior, accounts, permissions, or editor data. An in-app updater cannot be relied on to update an immutable Nix store path; app launch and update behavior have not been tested.
