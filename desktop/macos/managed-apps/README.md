# Vendor desktop artifacts on Apple silicon

`import ./default.nix { inherit pkgs; }` returns the `chatgpt` and `claude` app bundles, the raw `tailscaleInstaller` PKG and a `tailscale` package that exposes it under `share/tailscale/Tailscale.pkg`. These downloads use fixed versions and hashes. Building stages the files without launching the applications, requesting permissions or running installers. Run the standalone installer only during an explicitly approved network maintenance window.

## Release review · 31 December 2026 UTC

The table records the stable releases at the time of review. Compare each download’s SHA-256 with its Nix source, then verify the signature and version separately. Stop if an identity changes. Installer receipts, application launch and client sign-in require separate checks after adoption.

| Selection | Release and upstream source | Publisher team and ownership |
| --- | --- | --- |
| ChatGPT | [26.1218.102019](https://persistent.oaistatic.com/codex-app-prod/appcast.xml) | `2DC432GLL2` · signed application |
| Claude Desktop | [20.12914.0](https://downloads.claude.ai/releases/darwin/arm64/RELEASES.json) | `Q6L2SF6YDW` · signed Apple silicon application |
| [Cursor editor](cursor.md) | [3.37.9](https://api2.cursor.sh/updates/api/download/stable/darwin-arm64/cursor) | `VDXQ22DGB9` · signed Grok Build image contents, packaged as Cursor |
| [Antigravity IDE](antigravity-ide.md) | [2.10.0](https://antigravity.google/download#antigravity-ide) | `EQHXZ8M8AV` · signed IDE, independent of the Hub and CLI |
| [Firefox](firefox.md) | [162.0.2](https://www.firefox.com/en-US/firefox/162.0.2/releasenotes/) | `43AQ936H96` · signed application, browser store handles extensions |
| [Stats](stats.md) | [3.1.6](https://github.com/exelban/stats/releases/tag/v3.1.6) | `RP2S87B72W` · signed application, widgets and helpers |
| [OmniWM](omniwm.md) | [0.9.7](https://github.com/OmniNull/OmniWM/releases/tag/v0.9.7) | `VF8LDJRGFM` · signed app and control client, IPC protocol 26 |
| [1Password](onepassword.md) | [8.12.50](https://releases.1password.com/mac/stable/) and [CLI 2.44.0](https://app-updates.agilebits.com/check/1/0/CLI2/en/0/N) | `2BUA8C4S2C` · stage the managed PKG, select one CLI and keep the alternate GUI out of the profile |
| Tailscale | [1.106.7](https://pkgs.tailscale.com/stable/appcast.xml) | `W5364U7YZB` · stage the standalone PKG and review the live network client independently |

[Zed 1.33.0](https://zed.dev/releases/stable) and [mpv 0.42.0](https://github.com/mpv-player/mpv/releases/tag/v0.42.0) come from nixpkgs. [The bundle finalizer](source-bundles.nix) gives them local ad hoc signatures. Check their pinned source provenance through nixpkgs and verify the finished bundles with `codesign --verify --strict`. They have no vendor team ID.

## Update ownership

Before copying Claude Desktop, compare the installed bundle version with the new pin. An existing copy can update independently. If the installed copy is newer, review the release feed, artifact hash and Developer ID before switching. Keep the live copy intact until the version difference is resolved. Do not infer updater enforcement from the Nix version alone.

The Tailscale package exposes the [CLI shipped inside the standalone Mac app](https://tailscale.com/docs/reference/tailscale-cli) as `tailscale`. It sets `TAILSCALE_BE_CLI=1` for that process. The staged PKG version and the running application version can differ. Use `tailscale version` and `setup integrations check tailscale` for the live device. If the system app is missing, the launcher reports the problem and exits without installing it, opening a GUI or starting a second network service. The [offline test](test-tailscale-cli.nix) uses a disposable command to check argument forwarding, output, exit status and the missing-app case.

The Apple silicon workstation selects signed Stats when `macos.managedApps` is enabled. Set `macos.signedStats = false` for the Nixpkgs build. Switching signing identities can require fresh Location Services and Bluetooth approval. Run the [offline verification](stats.md) before adoption and check the [live readings](../permissions/README.md) afterwards.

Tailscale recommends the [standalone PKG](https://pkgs.tailscale.com/stable/) and requires the app in `/Applications` for its system extension. Review the installer, an independent recovery route and [vendor instructions](https://tailscale.com/docs/install/mac) before a manual install or upgrade. Preserve the current connection until then. The standalone [policy](https://tailscale.com/docs/features/tailscale-system-policies) `SUAutomaticallyUpdate = false` requires user input before updates install; it does not disable checks.

Claude documents `disableAutoUpdates = true` in a [managed configuration profile](https://support.claude.com/en/articles/12622667-enterprise-configuration-for-claude-desktop) for domain `com.anthropic.claudefordesktop`. The documented policy is for Team or Enterprise administration; whether it applies to a particular unmanaged installation needs verification. A machine-level policy can cause other user-level settings to be ignored. No profile is installed here. OpenAI documents [`features.in_app_updates = false` in `requirements.toml`](https://learn.chatgpt.com/docs/config-file/config-reference) to disable in-app updates. This is a managed requirement; applicability and enforcement on an individual installation need verification. A read-only Nix store is not evidence of a supported self-update control. Review each policy and update cadence before adopting these artifacts.
