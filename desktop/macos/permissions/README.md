# macOS app and widget preflight

The [catalog](manifest.json) covers 50 app and helper identities, including the editor, terminal, creative tools and separately signed computer-use helpers. The command is read-only and runs on demand.

```sh
workstation-permissions --app stats
workstation-permissions --app raycast --verify
workstation-permissions --app codex-computer-use --verify --json
workstation-permissions --verify --json | jq '.selectedWithoutChecklist'
```

## Verify an installation

1. Check the intended app bundle and any duplicate copies. The default report reads selected metadata without launching an app. A missing copy reports `unavailable`. A recognized copy reports `unverified` until you test its behavior. A path, identifier, version or signature conflict can require `review-identity`.
2. Add `--verify` to invoke the pinned [origin check](../app-origins/README.md), Apple's `codesign` and selected read-only updater queries. Checking every app can read large bundles and take several minutes. For the fastest check use a single `--app`. Record the intended version, actual path and signed identity before changing permissions. Review duplicates against project requirements. Keep one approved active version and verify an archive before retiring an older installation.
3. Confirm the requesting app or helper in [Privacy & Security](https://support.apple.com/guide/mac-help/change-privacy-security-settings-on-mac-mchl211c911f/mac). Enable the needed feature through its supported prompt or pane, then reopen the app when requested. Follow the checklist using a synthetic project or document. Check again when a bundle, team, helper or install path changes.
4. Record only the version, feature, observation time and result in private operational notes. To reverse the grant, turn off that app's access in the same pane and retest. Keep permissions for the parent application and each helper separate.

A verified signature checks the bundle against the configured [code signing requirement](https://developer.apple.com/documentation/technotes/tn3127-inside-code-signing-requirements). It cannot prove a privacy grant, license, download origin or healthy runtime. `integrity-only` indicates no pinned external team. An incomplete bundle, unavailable file or signature problem can produce `verification-failed`. Preserve the installation and inspect the signed vendor copy before replacement. A running path is a point-in-time observation. Nested helpers and versioned app trees may lack a running-path observation.

On enrolled Macs, [Apple's Privacy Preferences Policy Control payload](https://support.apple.com/guide/deployment/privacy-preferences-policy-control-payload-dep38df53c2a/web) supports only specific permission and management combinations. A personal Mac still needs owner interaction for grants such as [screen and audio capture](https://support.apple.com/guide/mac-help/control-access-to-screen-and-system-audio-recording-mchld6aa7d23/mac). Never copy another machine's privacy database or redirect approval prompts. Neither this utility nor system activation grants access.

See [update ownership](../updates.md) for which controls are writable and what needs a managed deployment.

## Separate identity and policy checks

- **ChatGPT.** `workstation-permissions --app chatgpt --verify --json` compares the [system requirement](https://learn.chatgpt.com/docs/config-file/config-reference) with two stored Sparkle values. When `updateConflict` is true, at least one known switch conflicts with the system value. False requires all three values to agree, including when all allow updates. Null indicates insufficient evidence. Verify the effective policy separately. On standalone Python 3.10 the TOML comparison is unavailable.
- **Support copies.** For an app with reviewed secondary paths, `supportCopies` lists counts of approved and running copies from the signed [origin check](../app-origins/README.md). Unverified secondary paths still require review. The checklist never searches Application Support for other apps.
- **Document handlers.** `--app source-in-code` checks an alternate viewer declaration. Use `setup openers diff --json` to verify actual associations separately. QLMarkdown and Syntax Highlight have their own Quick Look checks.
- **Maxon.** Use `--app maxon-app` for the signed Maxon manager and `--app cinema4d` for the creative application. The manager, its installer, its helper processes, and product licensing are separate checks.

## Wi-Fi and Bluetooth

1. Verify the active app, especially when both a managed and a legacy copy
   appear. Check the version in the app’s About window. If the **icon** is
   missing, check System Settings → Menu Bar, the app’s widget selection
   and any menu bar manager first.
2. In [Stats 3.1.6](https://github.com/exelban/stats/blob/v3.1.6/README.md#L77-L80)
   enable Network and open the Network popup. Look for
   [Allow access to Wi-Fi details or Open Location Settings](https://github.com/exelban/stats/blob/v3.1.6/Modules/Net/popup.swift#L531-L541).
   In System Settings → Privacy & Security → Location Services, review the
   system switch and the entry for **Stats**. If you want this feature,
   allow the correct copy, quit and reopen it, and check the name locally
   while connected to Wi-Fi. A speed widget can work without a network name.
   Verify [RSSI in dBm](https://github.com/exelban/stats/blob/v3.1.6/Modules/Net/popup.swift#L546-L561)
   separately. A missing signal alone does not diagnose a denied permission.
3. For **OmniWM** shell widgets, review the entry for OmniWM instead.
   Its [usage descriptions](https://github.com/OmniNull/OmniWM/blob/v0.9.7/Info.plist#L31-L42)
   cover Wi-Fi names and Bluetooth devices. Granting one app access leaves
   the other app’s decision independent.
4. To check connected peripherals, enable the relevant Bluetooth module or
   widget. Visit System Settings → Privacy & Security → Bluetooth for the
   requesting app. Compare an already connected accessory against System
   Settings → Bluetooth. Battery support varies by device. Do not pair,
   disconnect or share device names to validate this.

Review each optional feature separately. Location access can reveal where
the Mac is. Screen recording exposes window contents. A user can turn an
app's access back off in the same [Privacy & Security settings](https://support.apple.com/guide/mac-help/mchl211c911f/mac).
If an app is missing from the list, invoke the feature first and check for
its prompt. On a managed Mac, check with the device administrator if
controls are unavailable. No URL scheme, privacy database or automated
permission change is needed.

## What the evidence means

- **Bundle** checks only named applications in `~/Applications/Home Manager Apps`,
  `/Applications` and `~/Applications`. Identifier and version matches are
  metadata comparisons. They cannot confirm a trusted signature, the running
  copy, a loaded widget or a client’s current authorization.
- **Usage text** means a matching app’s Info.plist includes a nonempty
  description for that capability. A missing declaration does not prove
  refusal. **Module resources** checks for the eight selected kinds of
  Stats framework config files. Hardware and runtime support can differ.
- **Profile** reads only the eight Stats module flags from the target
  `~/.config/setup/templates/macos-defaults.json`. Missing or invalid flags
  are unknown. The active settings can differ. The Nix consumer owns
  these choices. Adjust the relevant `*_state` flag in its defaults and
  review the resulting preference diff before applying changes.
- **Verification** is manual. Confirm CPU/GPU and memory in Activity Monitor,
  storage in General → Storage, portable battery in Battery, and display modes
  in Displays. Temperature and fan data depend on the hardware. Missing
  readings are not zero. [Stats documents sensor variation and sampling costs](https://github.com/exelban/stats/blob/v3.1.6/README.md#L82-L91).
  Check the display layout separately from screen capture rights.
- **Privacy**. No network, device, location, live widget or TCC query runs.
  No names of networks or devices, hardware identifiers, account data or
  coordinates belong in this report. If tracking a manual test, record only
  the app, version, feature, time and outcome.

## Packaging and tests

Include `(import ./desktop/macos/permissions { inherit pkgs systemApps; })` in a Darwin
package list. Use the same installer pins as `workstation-app-origins` or omit `systemApps` for none. No activation, login job or extra daemon is required. The
installed manifest is under `share/workstation-permissions/manifest.json`.
A checkout also works directly with Python 3.10+ and its standard library.

```sh
python3 -IB desktop/macos/permissions/permissions.py --app stats
python3 -B desktop/macos/permissions/test.py
```

The version 1 JSON report has `apps` keyed by the `--app` identifiers in
`manifest.json`. Each app has reference links, observed copies and checks.
`permissionStatus` is always `unknown` and `readings` is `not-probed`.
Exit 0 means the checklist was produced, including when a copy is missing.
Invalid arguments exit 2. `originStatus` reports availability of the installed inventory helper, and `selectedWithoutChecklist` counts expected bundle IDs outside the permission catalog when the complete origin check ran. Each app includes `originIssues`, `availability` and `updateChecks`. In verification mode, a recognized copy includes `running`, `expectedLocation`, `matchesPin` and `signature`. Null means no comparison was possible. A checklist's reference version can differ from a newer selected pin.

The standalone Python file has no pinned inventory helper or generated update reference. Use the packaged command for full verification. Only the reviewed updater values are compared, and actual preference values are omitted. The tests use invented bundles, mock native checks and an isolated profile. They cover missing and duplicate copies, unexpected identifiers, symlinks, helpers, versioned directories, mismatched types and unavailable evidence.
