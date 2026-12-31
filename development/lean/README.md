# A Lean default that follows the Nix profile

The profile exposes `lean` and `lake` through [Elan](https://lean-lang.org/doc/reference/latest/Build-Tools-and-Distribution/Managing-Toolchains-with-Elan/).
The compiler lives under `share/lean-workstation/toolchain` so its bundled
tools never displace the user’s compilers. Apple silicon uses the
[official Lean 4.37.1 archive](https://github.com/leanprover/lean4/releases/tag/v4.37.1)
with a fixed SHA-256. Linux uses `pkgs.lean4` from the consumer's lock.
An alternative Nix compiler can be passed as `compiler` to [the package](default.nix).

## First use

Inspect `lean-workstation status` after activating the profile. This reads
the registered link and configured default locally. A nonzero result means
the workstation compiler is not both registered and the default, or a
conflict needs attention. The command never runs the project or installs
a toolchain. It uses the current `ELAN_HOME` or `~/.elan`.

| Desired behavior | Action |
| --- | --- |
| Set the fallback on a fresh account | Run `lean-workstation enroll`. It registers the alias and selects it with `elan default workstation`. |
| Keep another default | Run `lean-workstation link` and use `lean +workstation --version` or `lake +workstation --version` when needed. |
| Keep a project pin | Read its `lean-toolchain` first. Use `elan dump-state --no-net` to inspect local resolution. Run `lake env lean --version` only when its dependencies are available and the checkout is trusted. |

Both registration commands are repeatable. They refuse to replace another
owner of the name `workstation`. Enrollment changes the default only when
settings are absent or identical to a pristine file emitted by the pinned
Elan. Elan can discard comments and unknown keys when rewriting settings.
Review a customized configuration separately before changing its default.

No hook runs on login and no global `ELAN_TOOLCHAIN` or `LEAN_PATH` is set.
A project pin or explicit override remains authoritative. An official
version pin can request a separate download even when the Nix compiler
reports the same version. Keep that pin stable across workstation upgrades.
Use [lean-pad](../README.md#lean-experiments) for a separate Mathlib scratch
project. No project initialization, cache download or dependency update
is part of enrollment.

## Create a Mathlib scratch project

Choose a [release supported by Mathlib](https://github.com/leanprover-community/mathlib4/blob/v4.37.1/lean-toolchain).
Initialization uses the network and writes the scratch directory, the
selected Elan toolchain and Mathlib's local cache. One clean Apple silicon
test with 4.37.1 used about 7.6 GiB for the project, 3.3 GiB for the
separately pinned compiler and 478 MiB for the cache. Other versions,
platforms and existing downloads change the space required.

```sh
lean-pad init leanprover/lean4:v4.37.1
printf 'import Mathlib\n#check Nat.Prime\n' | lean-pad --scratch
```

Use an absolute `LEAN_PAD_DIR` for a separate scratch project. Otherwise the
location is `$XDG_DATA_HOME/lean-pad` or `~/.local/share/lean-pad`.
`init` accepts an exact release or release candidate and refuses existing
directories. It suppresses the [automatic cache pass](https://github.com/leanprover-community/mathlib4/blob/v4.37.1/lakefile.lean#L193-L222)
during project creation, then invokes the pinned Lake cache command once.
If a toolchain download fails before creating files, the empty directory
is released for retry. A partial project stays in place. Inspect it before
continuing or choose a fresh directory. For a failed cache fetch after
creation, run `lake +leanprover/lean4:v4.37.1 exe cache get` inside the
project, substituting the exact version in its `lean-toolchain` file.

For a small compiled module, `lake env leanchecker --fresh ModuleName`
replays the module and its imports. Give the module name explicitly.
In 4.37.1 the [checker](https://github.com/leanprover/lean4/blob/v4.37.1/src/LeanChecker.lean#L93-L159)
treats an invocation with only `--help` as a check of the current project.
A fresh replay with Lean's kernel and an independent implementation answer
different questions. For the bundled `lean4lean`, direct replay rejected
the test module's binary header on Apple silicon. [Lake’s export route](https://github.com/leanprover/lean4/blob/v4.37.1/src/lake/Lake/CLI/Check.lean#L869-L880)
worked for the same declaration. In a trusted project, export it with
`lake env leanexport ModuleName -- theoremName` to a new file, then pass
that file to `lake env lean4lean --import`. Check the theorem statement
and `#print axioms theoremName` separately.

## Upgrade and recovery

Elan stores a link through a stable profile path, ordinarily
`~/.nix-profile/share/lean-workstation/toolchain`. When an integrated Home
Manager profile exposes only the command directory, the launcher can also
use `$XDG_STATE_HOME/home-manager/gcroots/current-home/home-path`. It checks
that this path contains the selected compiler before linking it. A profile switch or
rollback changes its target. Confirm the selected version outside a
project after switching. If retiring the group, select a working alternate
default and verify its resolution before removing the alias. Never remove
the Elan directory or a project pin as a shortcut.

When updating the Apple release, compare the asset name and digest against
[the release metadata](https://api.github.com/repos/leanprover/lean4/releases/tags/v4.37.1).
Keep the compiler and Mathlib versions independently reviewable. Test the
Nix package with a disposable home from the public repository.

```sh
nix build --no-link --impure --expr '
  let pkgs = (import ./nix/test-nixpkgs.nix).legacyPackages.${builtins.currentSystem};
  in import ./development/lean/test.nix { inherit pkgs; }'
sh development/test-lean-pad.sh
```

The [isolated check](test.nix) compiles a small standard-library example,
uses a nested project pin and a local Lake scratch fixture, and tests
repeated registration, an alternate default, custom settings, link
conflicts and profile rollback. Mathlib network access is outside this test.
