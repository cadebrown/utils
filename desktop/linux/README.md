# Linux niri session

`default.nix` takes Linux `pkgs` and a `theme`, returning `homeManager`, `systemModule` and `packages`. Import the first into Home Manager and the second into NixOS. Theme font and mono are font family names. Background, foreground, muted, accent, cyan, red, green and border use `#rrggbb` strings. Install the fonts named by the theme separately.

For the complete workstation, set the options under `options.desktop.linuxOptions`. For a standalone module, pass them directly.

| Option | Behavior |
| --- | --- |
| `extraDisks = [ "/data" ];` | Adds one Waybar module per extra mount alongside the root disk. |
| `codeDefaults = true;` | Uses the VS Code desktop entry for text and source types on NixOS. Requires VS Code and the workstation source types from the editor profile. |
| `firefoxVendorExtensions = true;` | Installs three pinned extensions through Firefox policy. |
| `steam = true;` | Selects the NixOS Steam module on x86-64 Linux. Off by default, including on the complete workstation. |

The standalone module defaults to no extra disks and all three switches off. The full workstation selects the editor defaults and Firefox pins.

The caller supplies the niri configuration and starts the session with `niri-session`. Its graphical session target starts the bar, idle manager and authentication agent. Mako is D-Bus activated. Do not launch another instance of these programs in niri startup. The NixOS module provides the login, audio, portal and PAM configuration; standalone Home Manager needs equivalent host services. NVIDIA systems receive a niri buffer-pool profile only when the NixOS NVIDIA driver is selected.

For a monitorless host, [start a disposable agent desktop](agent-desktop.md) explicitly. It has its own Wayland display and a private viewer socket. The normal login session can stay inactive.

## Desktop behavior

Hover over CPU to see average frequency and over RAM for GiB used. Network hover shows the interface, address, prefix and incoming and outgoing bytes per second. These values refresh every two seconds using Waybar's own [CPU](https://github.com/Alexays/Waybar/wiki/Module:-CPU), [memory](https://github.com/Alexays/Waybar/wiki/Module:-Memory) and [network](https://github.com/Alexays/Waybar/wiki/Module:-Network) modules. [Disk](https://github.com/Alexays/Waybar/wiki/Module:-Disk) usage refreshes every 30 seconds with decimal TB in the tooltip. The Fuzzel launcher uses Foot for terminal entries without requiring a running Foot server.

The [MIME defaults](code-mime.nix) live in the NixOS fallback association file. This leaves the user's writable `mimeapps.list` available for a more specific choice. System defaults affect other users without overrides. A browser still owns web links. No generic binary, archive, MPEG stream or directory handler changes. Inspect detected types and effective associations with `setup openers diff` in the graphical session. Distinct TypeScript and video types can share a suffix. Review the detected type before changing a default. See the [XDG lookup order](https://specifications.freedesktop.org/mime-apps-spec/latest/default.html) and [opener guide](../../editors/openers/README.md).

## Keyring

The NixOS module patches GNOME Keyring for a [queue bug](https://gitlab.gnome.org/GNOME/gnome-keyring/-/issues/160) that upstream has not fixed. Three programs asking to unlock a locked keyring at the same time could jam the daemon. Each later `gh` or browser lookup then waited for its timeout until the daemon restarted. The [test](test-gnome-keyring.py) uses a private bus and a throwaway keyring, and reports when the packaged daemon no longer needs the patch.

```sh
nix build --no-link -L .#checks.x86_64-linux.gnome-keyring
```

## Application updates

The Firefox package follows the Nix lock. The browser policy disables its updater, telemetry, studies and Pocket. The opt-in [extension pins](firefox-extensions.nix) use SHA-256 fixed downloads from Mozilla Add-ons for Vimium, uBlock Origin and Firefox Color. Firefox reads the local archive paths using [ExtensionSettings](https://mozilla.github.io/policy-templates/#extensionsettings). The profile keeps Firefox signature verification and disables self-updates only for these three add-ons. Other extensions retain their own policies. Firefox Color has no mandatory palette.

Refresh a pin by reviewing the upstream version, minimum browser and new permissions, then replace the versioned URL and hash together. Test the archive and check the active profile in `about:policies` and `about:addons` after restarting Firefox. The archive check below verifies metadata and the presence of the signature file. Firefox performs the actual signature validation. Check for a newer installed add-on before adopting an older pinned release.

With Steam, review the consumer's unfree-package policy and graphics support first. The NixOS module supplies its launcher and runtime. Valve owns subsequent Steam client and game downloads. No Remote Play, server or LAN transfer firewall options are selected. Preserve user game data through package changes.

## Checks

Evaluate both module systems against local source trees, without activating them:

```sh
nix eval --impure --json --expr 'import ./desktop/linux/test.nix {
  nixpkgs = /path/to/nixpkgs; homeManager = /path/to/home-manager;
}'

nix build --no-link --print-out-paths --impure --expr '
  import ./desktop/linux/test-firefox.nix {
    pkgs = (import ./nix/test-nixpkgs.nix).legacyPackages.${builtins.currentSystem};
  }'
```

Evaluation does not exercise a graphical login, hardware, screen sharing, notification delivery or suspend/resume; test those in a disposable Linux session before adoption.
