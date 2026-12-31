# macOS app and widget preflight

Use `workstation-permissions --app stats` when the menu shows traffic but
the Wi-Fi name is unknown. Run `workstation-permissions --json` for all
eight app checklists. The command is read-only and runs only on request.

## Wi-Fi and Bluetooth

1. Verify the active app, especially when both a managed and a legacy copy
   appear. Check the version in the app’s About window. If the **icon** is
   missing, check System Settings → Menu Bar, the app’s widget selection
   and any menu bar manager first.
2. In [Stats 3.0.21](https://github.com/exelban/stats/blob/v3.0.21/README.md#L59-L71)
   enable Network and open the Network popup. Look for
   [Allow access to Wi-Fi details or Open Location Settings](https://github.com/exelban/stats/blob/v3.0.21/Modules/Net/popup.swift#L451-L469).
   In System Settings → Privacy & Security → Location Services, review the
   system switch and the entry for **Stats**. If you want this feature,
   allow the correct copy, quit and reopen it, and check the name locally
   while connected to Wi-Fi. A speed widget can work without a network name.
   Verify [RSSI in dBm](https://github.com/exelban/stats/blob/v3.0.21/Modules/Net/popup.swift#L465-L494)
   separately. A missing signal alone does not diagnose a denied permission.
3. For **OmniWM** shell widgets, review the entry for OmniWM instead.
   Its [usage descriptions](https://github.com/OmniNull/OmniWM/blob/v0.9.5/Info.plist#L30-L41)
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
  readings are not zero. [Stats documents sensor variation and sampling costs](https://github.com/exelban/stats/blob/v3.0.21/README.md#L73-L80).
  Check the display layout separately from screen capture rights.
- **Privacy**. No network, device, location, live widget or TCC query runs.
  No names of networks or devices, hardware identifiers, account data or
  coordinates belong in this report. If tracking a manual test, record only
  the app, version, feature, time and outcome.

## Packaging and tests

Include `(import ./desktop/macos/permissions { inherit pkgs; })` in a Darwin
package list. No activation, login job or extra daemon is required. The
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
Invalid arguments exit 2. The tests use invented bundles and an isolated
profile, including duplicate, unreadable and unexpected copies.
