# macOS preference reconciliation

`workstation-defaults` manages scalar preference leaves for the current user.
By default they apply across hosts. `NSGlobalDomain@CurrentHost` uses the global
application domain scoped to [this Mac](https://developer.apple.com/documentation/corefoundation/kcfpreferencescurrenthost).
It has its own comparison and rollback entries. Check the same key with
`defaults -currentHost read NSGlobalDomain KEY`. Use a matching version of the
helper when reviewing or applying a template. The input is JSON mapping domain
names to top-level preference keys, whose values are scalars or nested
objects of scalar leaves. `NSGlobalDomain` maps to the Core Foundation global
application domain. Null and empty objects are not desired values. Arrays are
restricted to the paths below.

The `com.apple.Safari@Container` scope gives the four supported Safari switches
distinct identities. A prior all-host receipt still rolls back in the same
domain it originally changed. The new scope uses `/usr/bin/defaults` because
an unrelated executable can see a different user domain from Safari’s app
container. The current domain is parsed in memory. Only selected scalar values
enter a plan or receipt. A change writes or removes a single approved key.
Unexpected types and read errors block the change. Close Safari before
applying and verify its visible controls after opening it again.

## Managed arrays

- `com.apple.finder / StandardViewSettings / ExtendedListViewSettingsV2 / columns`:
  an ordered list of dictionaries containing exactly `identifier` (string),
  `visible` and `ascending` (booleans), and `width` (integer). Identifiers must
  be unique. Live widths can also be real numbers and are retained exactly in
  the rollback receipt.
- `com.apple.symbolichotkeys / AppleSymbolicHotKeys / <numeric ID> / value / parameters`:
  exactly three integers.

For Finder list icon sizes, text sizes and column widths, an exact integral
number of points compares equally in integer and floating-point storage.
Fractional widths, boolean flags and all other preference types remain distinct.
Receipts retain the observed types for rollback.

An array is one managed leaf, so ordering matters. The Finder array is replaced
only if every existing column identifier is selected and no existing column
contains an extra field; otherwise apply stops before any preference write.
Reconcile those fields manually or leave the array unmanaged. The receipt
records the original array and rollback refuses intervening array changes.
An existing non-dictionary along a desired dictionary path stops the operation.
Unrelated dictionary members are retained, including property-list values that
are not supported as desired leaves.

Build directly with `swiftc Preferences.swift -o workstation-defaults`, or
import `default.nix` with `{ inherit pkgs; }`. The commands are:

- `workstation-defaults diff [--from PATH]` reads live values and reports paths,
  actions and a SHA-256 plan fingerprint; it does not write state or preferences.
- `workstation-defaults apply` reads `~/.config/setup/templates/macos-defaults.json`.
  A first-seen difference or competing change is a conflict and blocks all
  preference writes. After reviewing a diff of that exact file, explicitly run
  `workstation-defaults apply --accept-reviewed FINGERPRINT`. The fingerprint
  binds the desired leaves, previous baseline and observed leaves. A changed
  plan must be reviewed again. If the desired value has not changed since the
  baseline, a user's differing value is preserved. A managed-policy key is not
  changed.
- `workstation-defaults rollback` restores the last transaction, or recovers an
  interrupted transaction, provided managed leaves have not subsequently
  changed. It restores the previous baseline too. It retains unrelated keys.
- `workstation-defaults self-test` uses synthetic in-memory values and an
  isolated temporary receipt; it does not touch user preferences.

The baseline and last receipt, containing preference values, are private files
under `~/.local/state/setup/macos-defaults/`. This directory must be owned by
the user and mode 700; its ancestors must not be writable by other users.
State access refuses symlinks; apply and rollback refuse root. Back up this
directory privately if recovery across machine loss matters. A write-ahead receipt is synchronized before any
preference write. If an apply is interrupted, run rollback before another diff
or apply. Rollback is limited to the latest transaction.

Close the relevant apps when practical before apply or rollback. Core
Foundation writes an entire top-level dictionary and offers no atomic
compare-and-swap: an external writer racing between the read and write can
still lose an unrelated change. The helper checks managed leaves immediately
before writing and verifies them afterward, but cannot eliminate that race.
Output includes paths and actions, never preference values. Diff and apply
return 1 for conflicts and 0 for success; invalid input, unsafe state and other
errors return 3.
