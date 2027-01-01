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

The [editor](../../editors/linux/README.md) and the [unified terminal](https://docs.grok.com/build/whats-new) are separate packages. The terminal wraps the vendor's embedded agent host and sets [GROK_DISABLE_AUTOUPDATER](https://docs.grok.com/build/settings/reference) for each invocation. The workstation keeps the editor's existing profile and does not install the former standalone agent. Running the [vendor installer](https://x.ai/cli/unified/install.sh) separately can change shell startup files and replace links.

| Command | Package | Expected behavior |
| --- | --- | --- |
| `grok-build` | Grok Build editor 3.37.9 | Open the editor. The compatibility name `cursor` resolves to the same executable. |
| `grok` | [Grok unified CLI](grok-unified.nix) 2.0.31 | Start the terminal. `grok --version` also reports the related 1.x public build in parentheses. Check the leading 2.x version and the unified marker. |
| `agent` | Same terminal | An existing higher-priority package can own this alias. Write `grok` in scripts. |
| `agy` | [Antigravity CLI](editor-clis.nix) 1.6.7 | Apple silicon and x86-64 glibc packages use upstream SHA-512 pins. |

Before retiring an old installation, verify the intended sign-in independently and review any scripts invoking `cursor-agent`. The direct terminal command uses different arguments. Keep user data in `.cursor` and `.grok`. Changing binaries does not combine accounts or subscriptions. The [sign-in guide](https://docs.grok.com/x-subscription/sign-in) distinguishes login from account linking and billing changes. The [account unification guide](https://docs.grok.com/x-subscription/unify-accounts) says linking Grok with Grok Build is permanent. Verify the exact accounts and obtain separate approval before linking.

Review upgrades against the [unified version feed](https://x.ai/cli/unified/latest). Compare the published [Mac digest](https://x.ai/cli/unified/agent-host-2.0.31-macos-aarch64.sha256) and [Linux digest](https://x.ai/cli/unified/agent-host-2.0.31-linux-x86_64.sha256) with independently fetched artifacts. Check the Apple silicon signature against developer team `5Y6N3AJ54S`. The vendor runtime can unpack under `GROK_HOME` on first use. The package uses temporary directories for its own checks and never signs in or launches a session.

To check the real command links and a synthetic collision without opening a
profile, run this command at the repository root on each target platform.

```sh
nix build --impure --no-link --print-out-paths --expr '
  let pkgs = import (import ./nix/test-nixpkgs.nix) {
    system = builtins.currentSystem;
    config.allowUnfreePredicate = p: builtins.elem (p.pname or "") [
      "cursor" "grok-build" "antigravity-cli"
    ];
  };
  in import ./harnesses/packages/test-editor-links.nix { inherit pkgs; }'
```

Nix runs upstream version and completion checks in its build environment.
The combined check verifies executable ownership. Client login, interactive
sessions and remote execution remain untested. To roll back, revert the
pin and rebuild the previous selection.
