# Which copy of an app is running?

Run `workstation-app-origins` after a profile change or when a launcher
shows two copies. It compares the selected Nix app bundles with the installed
paths and the [running applications reported by macOS](https://developer.apple.com/documentation/appkit/nsworkspace/runningapplications).
The command never starts, stops, installs, moves or updates an app.

```sh
workstation-app-origins
workstation-app-origins --all
workstation-app-origins --json
workstation-app-origins --release "$generation/home-path/Applications"
```

For example, this fixture has a renamed copy in a subfolder. A filename
comparison would miss it.

```text
1 bundle ID · 1 selected · 1 for review
org.example.demo · duplicate, running-elsewhere
  expect ~/Applications/Home Manager Apps/Demo.app · 1.0 (build 3)
  ~/Applications/Home Manager Apps/Demo.app · 1.0 (build 3)
  /Applications/Tools/Old Name.app · 0.9 (build 3) · running
```

Verify the installer, signature and contents before choosing a replacement.
Close the app normally after saving work. Check whether another user or
project needs that version. After an approved handoff, open the intended
bundle by path, rerun the check and confirm the launcher shows the right app.
Keep the prior version recoverable outside the search roots. A duplicate
can be an intentional side-by-side installation.

## Scope

- The profile defaults to `~/.nix-profile/Applications`. Each bundle supplies
  the expected relative path in `~/Applications/Home Manager Apps`, bundle
  identifier, short version and build number where present.
- The check inspects these roots, `/Applications` and `~/Applications`,
  including one level of app folders. Use `--deep` to search deeper
  subfolders. This can be slower and can find vendor support tools.
  Hidden folders, `.noindex`, directory links, Finder aliases and the
  insides of app bundles are excluded from discovery. Links to the
  same installation count once. A missing identifier, unreadable or
  oversized plist, or an app link outside the allowed roots and Nix
  store can prevent identification.
- A running match uses the ID and filesystem identity of the bundle
  containing the [running executable](https://developer.apple.com/documentation/appkit/nsrunningapplication/executableurl),
  falling back to its bundle URL. This is a point-in-time desktop check.
  An app that moved or was replaced while open can need a fresh launch
  for confirmation. Background processes, nested helpers, launcher
  caches and other users' sessions need independent checks.
- The report is local and can identify installed software. It omits
  process arguments, window titles, private home prefixes and unmatched
  running paths. Keep real reports out of public changes.

## System installers

An app that belongs in `/Applications` can have an explicit pin. Example
using an invented vendor and team ID:

```sh
workstation-app-origins --system-app "Vendor Tool" org.example.vendor 1.0 A123456789
```

The check compares the expected name, bundle ID, short version and
Developer ID signing team. For ordinary system pins it checks
[signing metadata](https://developer.apple.com/documentation/security/secstaticcodecheckvalidity(_:_:_:))
for every architecture with `kSecCSBasicValidateOnly`. This skips executable
and resource hashing. System pins with secondary paths use the stronger
check below. Home Manager bundles receive a path, version and build
comparison. None of these checks proves installer provenance or update policy.

From the repository's `desktop` directory, a Nix consumer can select
the optional [installer pins](system-apps.nix) for Apple silicon. The
versions follow the [profile's vendor packages](../managed-apps/README.md).
A staged update can report a mismatch until the owner adopts it.

```nix
import ./macos/app-origins {
  inherit pkgs;
  systemApps = import ./macos/app-origins/system-apps.nix { inherit pkgs; };
}
```

Omit `systemApps` for no installer pins, or pass your own list of
`{ name, id, version, team }` records. Including the command changes no
login behavior. Run it on demand in a signed-in desktop session.

## Vendor support copies

A vendor may install the primary bundle in `/Applications` and run a
second copy from Application Support. Declare each allowed location on
the system pin. Only the exact paths are inspected. The checker never
lists other support directories, even with `--deep`.

```nix
systemApps = [{
  name = "Vendor";
  id = "org.example.vendor";
  version = "1.0";
  team = "A123456789";
  secondaryPaths = [ "~/Library/Application Support/Example Tools/Vendor.app" ];
}];
```

For a standalone comparison, repeat `--secondary-path` after the relevant
`--system-app`. Quote the literal tilde so the shell leaves it intact.

```sh
workstation-app-origins --all --system-app Vendor org.example.vendor 1.0 A123456789 \
  --secondary-path '~/Library/Application Support/Example Tools/Vendor.app'
```

- The primary remains mandatory. A missing support copy is normal before
  first use. A link at any component beneath the home directory, an
  inaccessible path or an unexpected ID requires review. A support path
  cannot be assigned to more than one pin.
- Both bundles must match the pin's ID and version and agree on the build
  number. The checker verifies the Developer ID requirement, strict
  signatures, nested code and all architectures on both copies. This can
  take longer than a metadata-only check.
- A verified copy can run from its declared path without triggering
  `duplicate` or `running-elsewhere`. A process must match the bundle ID,
  exact support path and directory identity. An unexpected third copy
  still requires review. The check does not grant access, start an app
  or change any files.
- In JSON, `expected.secondaryPaths` lists allowed labels. Only a verified
  secondary has `copies[].approvedSecondary` set to true. Check `running`
  independently. Omitting the list restores the primary-only policy.

## Results

By default, text output shows findings. `--all` includes matching and
unselected apps. JSON schema version 1 always includes `apps` and
`unreadable`. Each app has an `id`, an optional `expected` record,
`copies` with paths, metadata and running flags, and `issues`. Apps
outside the profile appear without an expected record.

When an entry cannot be classified, `unreadable` still contains its path.
The optional `unreadableReasons` object maps those same paths to reason codes.
For example, `missing-bundle-id` means no usable identifier was found,
`missing-plist` means Info.plist is absent, and `invalid-plist` means
malformed metadata. `wrapped-layout` flags an outer bundle without the
standard plist whose `WrappedBundle` link names an app under `Wrapper/`.
The checker never follows that link and the bundle remains under review.
A redirected, nonregular or oversized file gets its
own code. `inaccessible` means the path or data could not be read. These
findings all require review. The report omits native error details and
property list contents.

| Finding | What to review |
| --- | --- |
| `duplicate` | Distinct installed bundles share an ID. |
| `missing` | The selected ID is absent from its expected path. |
| `unexpected-managed-app` | Home Manager Apps contains an unselected ID. |
| `version-mismatch` | The installed short version or selected build differs. |
| `signature-unverified` | A system bundle failed signing checks. |
| `secondary-unverified` | A declared support copy or its required primary failed verification. |
| `running-elsewhere` | The active copy is at another scanned path. |
| `running-unmatched` | A known ID is running with no matching copy in the scan. |
| `unreadable` | An app or folder needs separate inspection. |

Exit status 0 means no findings in scope, 1 means review the results,
and 2 means the input or desktop session could not be used. Resolve
missing or ambiguous profile inputs before relying on the report.

## Build and test

Run in this directory with the macOS Swift toolchain. The fixture uses
temporary app metadata, simulated running paths and a test signing check.
It covers primary-only installs, valid secondaries, missing primaries,
other running paths, unexpected duplicates, invalid signatures, mismatched
metadata, broken links, redirected folders and conflicting declarations.

```sh
swiftc -parse-as-library Origins.swift -o workstation-app-origins
swiftc -parse-as-library -D TESTING Origins.swift Test.swift -o origins-test
./origins-test
```
