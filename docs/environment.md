# Find tools and local documentation

Start with what you need to do. A package name, an executable name and a skill name can differ. A tool can also be present on a profile without an account, an active server or a project toolchain.

```sh
setup tools --groups
setup tools --groups waveform
setup tools --group hdl --commands
setup tools --commands rg
setup tools --check
setup tools --check rg --json
setup tools --docs 'rg(1)'
setup tools --docs jq
setup tools --settings bat
setup tools --settings --group shell --json
setup agents list skills --find profile-hdl
```

For example, `rg` is an executable supplied by `ripgrep`. The command lookup reports the owning package. The documentation lookup shows a generated guide, installed documentation directories, the pinned recipe when known and the upstream link. Check `command -v rg` before relying on a particular build in an active project. A global path, a development shell and a temporary virtual environment can select different executables.

Exact package and command matches sort first. Other matches remain visible. Package JSON also identifies commands and their groups. Two versions or builds with the same package name get distinct identifiers. Separate outputs such as `llvm.dev` retain their own owners. A package can be shared across several groups without duplicating its guide.

## Check what is installed

Run `setup tools --check` in the failing session. It compares the first executable on PATH with the matching file in the active Home Manager generation by device and inode. A symlink to the same file passes. A project environment, editor or bundled command can supply a different file. The check never runs the programs, reads their configuration or changes PATH. It covers external commands listed in the active catalog. Shell functions, aliases and packages without executables need separate checks.

An unfiltered run prints exceptions and totals. A search includes matches. JSON lists every checked name and its declaring packages. Exit 1 means a mismatch. A missing profile, invalid catalog or empty search result is an error. A clean login and a project shell can legitimately give different answers.

From the utilities checkout, `just installs` runs that comparison. On Apple silicon it also builds the two inspection helpers offline from the checkout's locked inputs. It checks the full default vendor catalog against installed bundles, then checks managed locations and duplicate or unexpected running copies. A locally customized selection should run its own installed helpers instead. Keep real inventories private. The first run needs the locked build dependencies in the local cache.

Use `workstation-mac-apps check-all` for the machine-readable vendor report and `workstation-app-origins --all` for copies outside the profile. A receipt, a matching installed version and a valid signing team answer separate questions. Confirm licensing and permissions inside the product. The [desktop guide](desktop.md) covers deployment.

## Read the installed manual

The package guide lists examples for selected commands and labels each reference by purpose. A manual page such as `rg(1)` names a specific document. The first section of the manual covers commands. Section 5 often covers configuration files and formats. A package can own manual pages whose names differ from every executable it installs.

For a trusted local build, start with the command and open the manual from the same package. This avoids another version earlier on the manual search path.

```sh
setup tools --docs 'rg(1)'
manuals=$(setup tools --docs ripgrep --json |
  jq -er 'first(.docs[] | select(.name == "ripgrep") | .docs[] | select(endswith("/share/man")))')
if test -n "$manuals"; then man -M "$manuals" 1 rg; fi
printf 'red\nblue\n' | rg -n blue
```

The example prints `2:blue`. Tool descriptions and help text can come from other sources. Use `--json` to see the complete `manualPages` array, offline `examples` and all `docs` paths. Human-readable results show at most eight page names per package. The build checks standard manual directories for actual files, including compressed ones. A missing entry can mean the manual is stored elsewhere or was omitted from the build.

Use a local text search to look inside the listed documents. For example, in a trusted installed profile, this finds the first few matching lines in ripgrep's manuals without fetching anything.

```sh
setup tools --docs ripgrep --json |
  jq -rj '.docs[] | select(.name == "ripgrep") | .docs[] | select(endswith("/share/man")) | ., "\u0000"' |
  xargs -0 -r rg -z -n -m 3 -- 'line number'
```

Review the paths of an unfamiliar catalog first. The built-in search uses package metadata. Compressed documents may need an additional decompressor, and binary formats may require a viewer.

The [settings manifest](profile.md#share-defaults-and-override-one-value) lists owned files, writable proposals, native domains, variable names, integrations and required manual steps. Inspect an uninstalled profile with `setup tools --settings --from /path/to/package-settings.json`. This command never opens an app. A record without a binding can describe a command that uses project options, an integration, an upstream default or a preference still to be captured. Verify behavior separately.

## Select a reusable group

The existing development option takes a list. For a compact environment with hardware tools, use the following selection inside the workstation profile.

```nix
{
  enable = [ "shell" "development" "agents" ];
  options.development.enable = [
    "native" "systemverilog" "hdl" "buildTools" "quality"
  ];
  options.agents.skillRoots = [ ".agents" ];
  fullDocs = true;
}
```

Each group contains its own packages, short description, practical guidance and prerequisites. Other capabilities such as Git, media and remote sessions contribute the same information. For an alternate compiler, use its versioned entry point and configure a fresh project build directory. Starting a model, signing in to a service and authorizing a device remain explicit actions.

## How a selection becomes documentation

1. Nix evaluates the selected groups. The inventory includes names and versions. The agent catalog includes a short description for each selected group. The login path never discovers commands by running them.
2. A build reads the selected outputs, executable files under `bin` and available manual, info, example and documentation directories. It packages references to nixpkgs recipes where available. It runs no target commands to discover their names.
3. Home Manager links `~/.config/setup/environment` to the resulting library. Each selected agent root receives one `profile-…` skill per group. Its `commands.md` links to the tool guides. Those guides stay in the library for on-demand lookup so hundreds of package entries do not compete for automatic skill selection.
4. The Rust CLI reads the generated JSON offline. Pass `--json` for scripting or `--from FILE` to inspect the same format from another build. The separate `setup agents list` command describes planned clients, skills, integrations and language routes.

Full documentation is on by default. It includes split documentation outputs when the package provides them. This can add downloads and build dependencies. Set `fullDocs = false;` to keep guides and references without requesting extra documentation outputs. A program with no packaged manuals still has a guide. Upstream websites remain online resources. A Nix recipe identifies how a package was produced and may point to its source archive.

For the selected Clang, LLVM and LLDB packages, full builds also include the separate manual packages from the matching LLVM release where available. Find pages with `setup tools --docs 'clang(1)'`, `setup tools --docs 'llvm-config(1)'` or `setup tools --docs 'lldb(1)'`. Only the documentation library needs these references. It leaves the compiler selection and global manual search path alone.

## Find a pinned source or release

The profile exposes `packageInputs` for packages with a fixed-output source. The [setup template](../templates/setup/README.md) and its catalog use the same package identifiers. A `hasInput` value of `true` in `setup tools --docs --json` means that the matching flake export can retrieve the pinned input. This avoids downloading every source tree when building the catalog. The input can be a binary release. It is the original input, before any distribution-specific patches.

| Evidence | How to use it |
| --- | --- |
| Local guide | Start with the installed version, owning profiles, commands and a small example when provided. |
| Manual, Info or documentation directory | Read the local files shipped with the package. |
| Nix recipe | Review build choices and patches. A recipe alone supplies no upstream manual. |
| Pinned input | `inputKind` distinguishes a repository snapshot, named archive, fixed file or unknown shape. The shape comes from fetch metadata. Inspect contents before assuming source is present. |
| Prebuilt components | `hasBinary` records an explicit upstream packaging declaration. A false value leaves the package's provenance unconfirmed. |
| Upstream reference | Check the release-specific documentation when the local outputs do not cover the task. |

Older version 1 catalogs still work. They lack the new page index and examples, and may only identify that an input exists.

The Go analysis group exposes `go-play` and `go-bundle` so that Ruby’s `bundle` and the SoX player keep their names. `go-play` starts a local service, including when passed `-h`. Do not use it for discovery.

## Verify independently

```sh
system=$(nix eval --impure --raw --expr builtins.currentSystem)
nix build --no-link --no-update-lock-file ".#checks.$system.environment"
python3 nix/test_environment.py
```

The Nix check exercises command discovery and documentation against real packages in a disposable home. The fixture tests cover symlinks, hidden wrappers, non-executable files, unsafe names, version conflicts and packages with no commands. For a full selection, expose the evaluated profile’s `library` as a flake output and build that output on its target platform. Keep untrusted files out of the inputs. A generated guide reports what the build supplied, never that a particular account can use a remote backend.
