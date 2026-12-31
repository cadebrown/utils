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

## Installer-backed desktop tools

The full Apple silicon desktop exposes `workstation-mac-apps`. Its [release catalog](vendor-pins.nix) has one record per installer. Nix selects the expected product version, HTTPS release and SHA-256. The executable checks installed bundles separately from archive hashes. A second check with `workstation-app-origins` covers duplicate IDs, mismatched versions and running copies at unexpected paths.

```sh
workstation-mac-apps list
workstation-mac-apps json | jq '.etcher'
workstation-mac-apps check unarchiver
workstation-mac-apps check etcher "/Volumes/Example/Etcher.app"
```

Listing the catalog and comparing local bytes never contact a release service. Use the actual path of a verified archive’s app in place of the example. Only `fetch` requests the selected archive. Choose a new directory and run as a normal user.

```sh
workstation-mac-apps fetch etcher "$HOME/Downloads/etcher-review"
workstation-mac-apps verify etcher "$HOME/Downloads/etcher-review/etcher.zip"
```

A bad hash, existing directory or unknown key stops the operation. A changed rolling URL requires an independent vendor review and pin refresh. Keep a verified copy of any installer needed for recovery. The catalog itself cannot make a vendor retain historical artifacts. Activation never mounts images, installs a privileged package, agrees to terms, opens an app or starts a subscription.

After reviewing the outer hash and any disk-image license, attach the image read-only. The `installer` command checks the inner installer separately. For example, use the paths shown for these sample mounts.

```sh
workstation-mac-apps installer fl-studio "/Volumes/FL Studio/Install FL Studio.pkg"
workstation-mac-apps installer cinema4d "/Volumes/Maxon Cinema 4D/Maxon Cinema 4D Installer.app"
workstation-mac-apps installer unity-editor "$HOME/Downloads/unity-review/Unity-6000.7.1f1.pkg"
```

Use the mounted volume's actual path. Package checks require a trusted, notarized Developer ID Installer and the selected team. The Maxon installer check verifies its bundle identifier, exact version and nested code signature. These checks perform no installation or account operations. Run `check` on the installed application afterward.

For a narrower selection, import `./desktop/macos/managed-apps/portfolio.nix { inherit pkgs; select = [ "etcher" "drive" ]; }`. This exposes `packages`, `pins`, `systemApps` and optional `installers.etcher` and `installers.drive` Nix targets. Use the corresponding system-app selection for the ownership report. Keep the selected flavor of an app under one owner. The Apple silicon local-ML group uses the vendor's Ollama distribution and requires permission for the `ollama` package under the consumer's Nix license policy.

The Unity Hub selection provides a `unity` command that verifies the exact bundled CLI hash and publisher before running it. Keep Hub and the editor as separate pins. The default editor check looks in the versioned Hub directory. If the standalone installer put the editor under `/Applications/Unity/Unity-6000.7.1f1/Unity.app`, pass that path to `workstation-mac-apps check unity-editor` and register the existing editor in Hub. The standalone installer changes permissions recursively under its installation root. Preserve existing editors elsewhere first. Never silently accept the vendor agreement. Maxon’s installer version is separate from the app’s shorter version string. Verify its exact patch through the installed suite's build marker.

### Handoff policy

- **Standard bundles.** Use the original archive's app. Check the signature before and after a copy with `workstation-mac-apps check NAME /absolute/path/App.app`. Quit the previous copy normally and confirm no nested helpers are running. Move the previous application into a private, non-indexed recovery directory. Preserve preferences and documents. Keep one active copy. If the new check fails, stop and restore the archived bundle only when its former path is free.
- **[Ollama](https://docs.ollama.com/macos).** The Apple silicon local-ML package supplies its command and libraries from the same signed desktop ZIP. Nix keeps the original in `share/ollama/Ollama-darwin.zip` and only the CLI resources on the user PATH. Review the system app and any existing CLI link before installing. Keep models outside the store. Check the existing listener before starting a local model server.
- **[Google Drive](https://support.google.com/docs/answer/10838124) and [FL Studio](https://www.image-line.com/fl-studio/download/).** Verify the outer disk, then inspect the inner PKG with `pkgutil --check-signature`. Verify the publisher and exact product before accepting the installer. Preserve synchronized data and drive mappings. Keep FL Studio plug-in installation and account enrollment separate.
- **[Unity](https://docs.unity.com/en-us/hub/cli-overview), [Maxon](https://support.maxon.net/hc/en-us/articles/212354258-How-do-I-install-my-products) and [TouchDesigner](https://derivative.ca/download).** Review the exact product, architecture, entitlement and optional components. Check a disposable copy of a project before opening the original in a new editor. A newer Hub can change CLI behavior. Keep editor installation and sign-in explicit.
- **[Steam](https://store.steampowered.com/about/).** The pinned disk provides a bootstrap. Keep an already newer signed bootstrap. Steam owns its client and game content updates. Preserve game libraries and user data.
- **[AutoMounter](https://www.pixeleyes.co.nz/automounter/) and [InstantView](https://www.siliconmotion.com/).** Check the distribution channel and any helper copy. Arrange an independent display and disconnect active volume users before an approved handoff. Do not change the application while a display or mounted share depends on it.
- **[VLC](https://www.videolan.org/vlc/).** Use the existing `vlc-image` package, `setup-vlc --check /Applications` and its bundled command. The separate installer catalog intentionally does not fetch a second VLC copy.

Use `bash desktop/macos/managed-apps/test-portfolio.sh /absolute/path/to/workstation-mac-apps` for offline CLI tests. Evaluate `desktop/macos/managed-apps/test-portfolio.nix` with the pinned Apple silicon package set and the reviewed license allowance. Keep private version observations, installer receipts and machine paths outside this public repository.
