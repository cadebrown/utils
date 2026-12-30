# Firefox for macOS

`import ./firefox.nix { inherit pkgs; }` returns the official en-US Firefox 162.0.2 Apple Silicon-compatible binary as `firefox-bin`. Its [Mozilla release archive](https://archive.mozilla.org/pub/firefox/releases/162.0.2/mac/en-US/) supplies a universal signed app. The Nix package preserves the app intact and exposes its executable as `firefox`. The binary's Firefox Terms of Use license is inherited from nixpkgs and requires the consumer to allow `firefox-bin` as unfree.

This differs from nixpkgs' source-built `firefox` and its wrapper: it does not inject wrapper preferences, enterprise policies, or the wrapper's update controls. Configure any required policy separately using a supported macOS mechanism; do not change signed bundle contents. An in-app update cannot be relied on to update an immutable Nix store path. No application launch, profile migration, update, or policy behavior has been tested by this package build.
