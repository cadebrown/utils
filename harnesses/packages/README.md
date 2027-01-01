# Optional vendor clients

Select both clients with `import ./harnesses/packages { inherit pkgs; enable = [ "kimi" "devin" ]; }`. By default neither is installed. Unknown IDs and unsupported platforms fail evaluation. The supported systems are Apple silicon and x86-64 Linux. Each package fetches a versioned executable or archive by its SHA-256. Selecting a package creates no account.

## Kimi Code CLI

The [2.12.0 release](https://github.com/MoonshotAI/kimi-code/releases/tag/%40moonshot-ai%2Fkimi-code%402.12.0) is separate from Kimi Code Desktop. The [vendor manifest](https://code.kimi.ai/kimi-code/binaries/2.12.0/manifest.json) publishes checksums for the raw binaries and compressed copies. The package retains the [MIT notice](https://github.com/MoonshotAI/kimi-code/blob/e5169a94aaa857c4c0267cef7597ba9b494e8586/LICENSE). It requires macOS 13.5 or later, or Linux with glibc 2.28 or later.

The wrapper sets `KIMI_CODE_NO_AUTO_UPDATE=1`. This disables routine update checks, prompts and background installs. [An interactive session can still check the minimum supported version](https://github.com/MoonshotAI/kimi-code/blob/e5169a94aaa857c4c0267cef7597ba9b494e8586/docs/en/configuration/env-vars.md). Review a new pin if the provider requires a newer version. Preserve any existing rollback copies outside the vendor installer's [temporary backup location](https://github.com/MoonshotAI/kimi-code/blob/e5169a94aaa857c4c0267cef7597ba9b494e8586/README.md).

## Devin CLI

[Devin CLI 3000.18.13](https://docs.devin.ai/cli/changelog/stable) requires explicit Nixpkgs permission for unfree software. Its [versioned manifest](https://static.devin.ai/cli/3000.18.13/manifest.json) identifies the archives with their companion tools and documentation. Review [the provider's terms and setup guidance](https://docs.devin.ai/cli) before signing in.

The profile generates a preview of the following field for `~/.config/devin/config.json`. Review it with `setup agents diff` and adopt with `setup agents apply`. Existing unrelated fields should remain intact.

```json
{ "auto_update": false }
```

This turns off background installation. The app can still check for releases, and a manual update remains available.

## Verify and update

Run this selection check at the repository root. It checks both platforms and rejects unknown client IDs without starting either client.

```sh
nix eval --offline --impure --json --expr '
  let nixpkgs = import ./nix/test-nixpkgs.nix;
  in builtins.map (system: import ./harnesses/packages/test.nix {
    pkgs = import nixpkgs { inherit system; config.allowUnfree = true; };
  }) [ "aarch64-darwin" "x86_64-linux" ]'
```

For each update, compare the new stable release with both platforms' vendor checksums. For Kimi also check the license at the release commit and compare the compressed artifact digests with the GitHub release. Verify that the expanded files match the raw hashes. Build each platform's packages before deployment. Fixed hashes verify exact bytes. They cannot guarantee runtime compatibility or account access. To roll back, restore the previous version and hashes together or reselect the previous generation.

## Editor clients

The workstation keeps one Nix package per explicit command. The [CLI pins](editor-clis.nix)
cover Apple silicon macOS and x86-64 glibc Linux. Equal or newer nixpkgs
versions take precedence. Each package keeps its existing launcher and
client-owned account state.

| Command | Selection reviewed 31 December 2026 UTC | Verification |
| --- | --- | --- |
| `grok-build` | [Grok Build editor 3.37.9](../../editors/linux/README.md) | Same signed Mac app or Linux AppImage as `cursor`. The two names resolve to one executable. |
| `cursor-agent` | [Legacy Grok Build CLI](https://docs.grok.com/build/agents-window/subagents) release `2026.12.29-c9d2c23` | Fixed release archives match the publisher’s [Mac](https://downloads.cursor.com/lab/2026.12.29-c9d2c23/darwin/arm64/agent-cli-package.tar.gz.sha256) and [Linux](https://downloads.cursor.com/lab/2026.12.29-c9d2c23/linux/x64/agent-cli-package.tar.gz.sha256) SHA-256 files. |
| `grok` | [Grok terminal stable channel](https://x.ai/cli/stable) 1.0.122 | Pin each platform’s SHA-256 from its versioned vendor binary. The Mac binary verified under publisher team `5Y6N3AJ54S`. |
| `agy` | [Antigravity CLI](https://storage.googleapis.com/antigravity-public/antigravity-cli/1.6.7/manifest.json) 1.6.7 | Both SHA-512 hashes come from the versioned manifest. The Mac binary verified under publisher team `EQHXZ8M8AV`. |

The [new CLI](https://docs.grok.com/build/whats-new) has a separate distribution. The vendor’s [unified Grok installer](https://x.ai/cli/unified/install.sh)
selects a different [agent-host release](https://x.ai/cli/unified/latest),
2.0.31 at review time. It can replace command links, add a background host
and change update-channel settings. Adopting it is a client migration.
The maintenance pins leave both independent clients in place. No installer
script runs in this profile. Review the `grok` update setting separately
with `setup agents diff`. Verify client-owned updater behavior before relying
on it.

The short name `agent` points to Grok when no other package supplies it.
A normal-priority package wins a collision with Grok’s low-priority alias.
Use explicit names in scripts and agent guidance.

To check the real command links and a synthetic collision without opening a
profile, run this command at the repository root on each target platform.

```sh
nix build --impure --no-link --print-out-paths --expr '
  let pkgs = import (import ./nix/test-nixpkgs.nix) {
    system = builtins.currentSystem;
    config.allowUnfreePredicate = p: builtins.elem (p.pname or "") [
      "cursor" "cursor-cli" "grok-build" "antigravity-cli"
    ];
  };
  in import ./harnesses/packages/test-editor-links.nix { inherit pkgs; }'
```

Nix runs upstream version and completion checks in its build environment.
The combined check verifies executable ownership. Client login, interactive
sessions and remote execution remain untested. To roll back, revert the
pin and rebuild the previous selection.
