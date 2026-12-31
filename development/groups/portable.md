# Portable command-line tools

Select `portable` in the development group list to include these utilities on a workstation. Use `setup tools --commands --group portable` to discover its executable names in a built profile. A consumer can omit this group from a minimal profile.

| Task | Defaults and boundaries |
| --- | --- |
| Find or inspect local data | Use `rga` for supported archive formats, `csvlens` for delimited data, `fx` for JSON and `hexyl` for binary files. Use `tldr` for short examples and `glow` to preview a Markdown file. Fetching documentation or indexes requires a separate network action. |
| Run GNU utilities | macOS keeps the system versions of find, grep, sed, tar and related utilities. For GNU behavior request `gfind`, `ggrep`, `gsed`, `gtar`, `gawk`, `gtime`, `gtimeout` and `ggetopt`. Linux uses the ordinary names. The Nix package priority gives GNU Parallel the `parallel` command and keeps `sponge` from moreutils. |
| Work on repositories | Use `jj` or `lazygit` explicitly. Installing `pre-commit`, `prek`, `entire` or the GitHub helpers does not install hooks, capture sessions, prune branches or sign in. Choose one hook manager per project. Review any recording and publication separately. |
| Compare a Nix environment | Use `nvd` for a closure comparison and `nix-tree` for dependency paths. Refresh a `nix-index` database deliberately. Review which package will run before invoking `comma`. |
| Build or inspect artifacts | Both `7z` and `7zz` link to the same upstream archiver. `crane` and `gcrane` come from go-containerregistry. Use the official [Excalidraw CLI](https://github.com/excalidraw/cli) for local PNG rendering. |
| Work with containers and hosted services | Select the container group for engines and runtimes. Inspect the target context and account before operations. Choose Podman first and the real Docker CLI where required. Installing these clients does not start a VM, change a socket or select a credential store. |
| Send notifications | The `ntfy` command comes from ntfy-sh. This module configures no external destinations, subscriptions, credentials or background service. |
| Access platform features | Only macOS selects `mas`. A command’s presence does not establish store sign-in, a license, or authorization to install anything. Profiling tools still depend on OS permissions. |

## Exceptions

The [Modal 1.6.2 build requirements](https://github.com/modal-labs/modal-client/blob/py/v1.6.2/py/pyproject.toml) exclude setuptools 84. The CLI uses [Modal 1.7.1](https://github.com/modal-labs/modal-client/blob/py/v1.7.1/py/pyproject.toml) with its supported setuptools 84 toolchain. The override is local to this CLI and expires when the locked package reaches that version. During a pin refresh, verify the native install checks before removing the override.

The Linux test sandbox receives the locked timezone database so the local-time
conversion test can look up `Etc/GMT+4`. This leaves the system timezone and
the environment of interactive shells untouched.

On macOS, Eternal Terminal 7.1.1 uses the
[upstream JSON output adapter fix](https://github.com/nlohmann/json/commit/e5a89d671f3627dbe2dac0dd481c01ea037c21e2)
for its bundled headers. Binary output had requested a nonstandard character
type that Apple’s C++ library deprecates. The package keeps its compiler
warnings and tests enabled. Linux uses the unmodified Nix package. Installing
the `et` client does not enable a remote server or open a port.

The Apple silicon overlay also fixes PocketSphinx 5.1.1, a dependency of
MarkItDown’s speech recognition tests. An empty language model could stop
the converter before it reported a missing n-gram count. The readers now
initialize the counts before validation. On a pin refresh, run the package’s
conversion tests with both valid and empty models.

The `fetch` attribute in this package set displays system information. For GitHub release assets, use the separately packaged `gh release download` with a reviewed repository and release. That covers a different workflow from fetching arbitrary paths at a commit. This group does not install the separate `dap`, `excalidraw-render` or `hyperframes` commands.

## Check a change

From the public project root, evaluate both package selections using the locked input. The test forces the derivations and rejects unsupported or broken packages.

```sh
nix eval --offline --impure --json --expr '
  let src = import ./nix/test-nixpkgs.nix;
  in builtins.map (system: import ./development/groups/portable-test.nix {
    pkgs = import src { inherit system; overlays = [ (import ./development/darwin-overlay.nix) ]; };
  }) ["aarch64-darwin" "x86_64-linux"]'
```

To verify the links on a native builder, run the following. It builds a disposable environment and checks executable paths without launching the tools.

```sh
nix build --no-link --impure --expr '
  import ./development/groups/portable-test.nix {
    pkgs = import (import ./nix/test-nixpkgs.nix) {
      system = builtins.currentSystem;
      overlays = [ (import ./development/darwin-overlay.nix) ];
    };
    verifyLinks = true;
  }'
```

Also build the complete consumer profile to catch overlaps with other groups. To undo the selection, remove `portable` from that consumer’s group list, review the resulting profile and use its normal activation procedure. Preserve project files and separately managed caches.
