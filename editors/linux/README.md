# Grok Build editor on x86-64 Linux

The workstation selects [a fixed AppImage](cursor.nix) through the existing
nixpkgs `code-cursor` builder on glibc Linux. The upstream package takes
over once it reaches the selected version. Other targets keep their current
package selection. The [Apple silicon editor](../../desktop/macos/managed-apps/cursor.md)
uses the matching vendor disk image.

## Release review · 31 December 2026 UTC

The [Linux](https://api2.cursor.sh/updates/api/download/stable/linux-x64/cursor)
and [Mac](https://api2.cursor.sh/updates/api/download/stable/darwin-arm64/cursor)
stable feeds both identified **3.37.9**. The locked nixpkgs Linux source was
3.27.22. The release ID in both feeds and artifact URLs ends in `ee92`.
Both products embed a different `product.json` commit ending in `ee90` and
report VS Code 1.151.1. Check each field against its own source.

The vendor [renamed the editor to Grok Build](https://forum.cursor.com/t/cursor-is-now-grok-build/179623/1).
The AppImage keeps the application ID `cursor`, data folder `.cursor` and
window class `Cursor`. The generated desktop entry remains `cursor.desktop`
and is searchable under either brand. It opens `grok-build`. The compatibility
command `cursor` and this editor command share one GApps wrapper.
The [terminal clients](../../harnesses/packages/README.md#editor-clients)
have separate names, releases and account state.

The [upstream builder](https://github.com/NixOS/nixpkgs/blob/c844c734907996d0ba3628f9b4815934b41e6248/pkgs/by-name/co/code-cursor/package.nix)
already handles dependencies, desktop integration and removal of the bundled
updater. Two details required adjustment.

- The editor now resolves its search binary from `@cursor/ripgrep-linux-x64`.
  The override points the existing replacement hook at that path and
  verifies it resolves to the Nix ripgrep executable.
- The generated desktop entry had two `MimeType` keys. The override merges
  the workspace type into the existing list, checks the window class and
  runs `desktop-file-validate` before accepting the package.

## Verify or roll back

On the target Linux architecture, from the repository root:

```sh
nix build --no-link --print-out-paths --impure --expr '
  let pkgs = import (import ./nix/test-nixpkgs.nix) {
    system = builtins.currentSystem;
    config.allowUnfreePredicate = p: (p.pname or "") == "cursor";
  };
  in import ./editors/linux/cursor.nix { inherit pkgs; }'
```

The build checks version metadata, launcher and search links, desktop MIME
registration and updater removal. It never opens an editor or starts a
profile. A digest verifies the exact downloaded bytes. Launch behavior,
authentication and update policy still need separate testing before adoption.
For rollback, restore the previous package selection and rebuild. Keep the
existing user data directory and review any vendor migration separately.

## Other editors checked in the same review

| Editor | Selected on both platforms | Official release evidence |
| --- | --- | --- |
| VS Code | 1.151.1 | [Stable patch notes](https://code.visualstudio.com/updates/v1_151) |
| Zed | 1.33.0 | [Stable release](https://github.com/zed-industries/zed/releases/tag/v1.33.0) |
| Helix | 25.07.1 | [Stable release](https://github.com/helix-editor/helix/releases/tag/25.07.1) |
| Antigravity IDE | 2.10.0 | [Linux feed](https://antigravity-ide-auto-updater-974169037036.us-central1.run.app/api/update/linux-x64/stable/latest) and [Mac feed](https://antigravity-ide-auto-updater-974169037036.us-central1.run.app/api/update/darwin-arm64/stable/latest) matched both pinned checksums. |

These versions matched the stable feeds at review time. The Antigravity IDE,
its CLI and the Antigravity hub are separate products.
