# Stats on Apple silicon

The [Stats package](stats.nix) preserves the signed application from
[Stats 3.1.6](https://github.com/exelban/stats/releases/tag/v3.1.6), build 863.
The [publisher](https://mac-stats.com/) distributes the app as free and open
source. The package includes the [release license](https://github.com/exelban/stats/blob/v3.1.6/LICENSE).
It is an alternative to the source-built `pkgs.stats`. Select a single provider.

## Check the candidate

From the public repository root on Apple silicon, build and verify the result.
These commands do not launch the app or install a login item.

```sh
result=$(nix build --no-link --print-out-paths --impure --expr '
  import ./desktop/macos/managed-apps/stats.nix {
    pkgs = import (import ./nix/test-nixpkgs.nix) { system = "aarch64-darwin"; };
  }')
bash desktop/macos/managed-apps/test-stats.sh "$result/Applications/Stats.app"
```

The [release metadata](https://api.github.com/repos/exelban/stats/releases/tags/v3.1.6)
gives SHA-256 `a6de60051f0d17b01f270c7813c9f2e79942e1dbf272b67c7a2504ba5dfd7026`
for the unsigned disk image. Nix checks this hash, extracts the app and keeps
its signature intact. The [offline check](test-stats.sh) verifies the installed
bundle layout, Apple Developer ID team `RP2S87B72W`, bundle ID
`eu.exelban.Stats`, arm64 code and nested code signatures. It also checks
the selected widget types, Bluetooth and location permission descriptions.
It does not test Gatekeeper policy, prompt for permissions or measure live
sensor data. The package supplies no `stats` launcher. For a manual start,
open the same Home Manager copy selected by the login job. Use the static
check for version inspection.

## Keep upgrades deliberate

The [updater](https://github.com/exelban/stats/blob/v3.1.6/Kit/plugins/Updater.swift#L220-L230)
calls its error a DMG signature failure. It actually checks the app inside
the mounted image and [compares its team with the running app’s team](https://github.com/exelban/stats/blob/v3.1.6/Kit/plugins/Updater.swift#L291-L331).
An ad hoc build has no signing team, even if its Info.plist contains a TeamId.
This also affects [Stats 3.0.21](https://github.com/exelban/stats/blob/v3.0.21/Kit/plugins/Updater.swift#L280-L309).

Select the shared `stats-refresh` preferences and verify that the update
interval is [`Never`](https://github.com/exelban/stats/blob/v3.1.6/Kit/types.swift#L41-L49).
The [startup logic](https://github.com/exelban/stats/blob/v3.1.6/Stats/helpers.swift#L132-L155)
then skips automatic release checks. A missing value defaults to silent
updates. Review the release tag, digest, license and signing identity on
each upgrade. Update the package and test together.

Keep a single login owner. [`LaunchAtLoginNext`](https://github.com/exelban/stats/blob/v3.1.6/Kit/helpers.swift#L76-L85)
is a migration marker. Verify the login item separately. The signed app
includes widgets, a login helper and an optional fan-control helper.
At launch, Stats [checks for an existing helper](https://github.com/exelban/stats/blob/v3.1.6/Kit/helpers.swift#L1108-L1149)
and can update it or [clean up a legacy installation](https://github.com/exelban/stats/blob/v3.1.6/Kit/helpers.swift#L1202-L1208).
Review any existing fan controls before switching.

The first change from ad hoc signing can require new privacy approvals.
Keeping the same [designated requirement](https://developer.apple.com/library/archive/technotes/tn2206/_index.html)
helps macOS recognize upgrades. Each permission has its own policy. After
an approved switch, verify the active bundle path, menu widgets, Wi-Fi
name and Bluetooth readings. Keep the previous generation for rollback.

## AltTab has a separate decision

The [AltTab 11.12.0](https://github.com/lwouis/alt-tab-macos/releases/tag/v11.12.0)
source is under [GPL-3.0](https://github.com/lwouis/alt-tab-macos/blob/v11.12.0/LICENCE.md).
The publisher’s [terms](https://alt-tab.app/terms) treat downloading the
prebuilt app as acceptance of a separate license. Window switching and
thumbnails remain free. Search, Auto Size and additional shortcuts can
depend on Pro. This package neither downloads nor selects AltTab.
