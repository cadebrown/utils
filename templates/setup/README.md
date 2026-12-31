# Start your own private setup

Copy this directory into an empty private Git repository. Add the published utility repository as a Git submodule at `utils/` and commit the template and the gitlink together. The public project does not need access to your private checkout.

Use `just plan` with Git, Python 3, just and a flake-enabled Nix. It exports the explicit inputs listed in `systems/inputs.txt` at HEAD plus the pinned utils tree and evaluates two sample inventories. The command deletes only its temporary export when finished. No system settings change. Run `just status` with Rust even without Nix.

Keep operating-system inputs under `systems/`, service definitions under `infra/`, Markdown under `wiki/`, the private site under `web/` and portable implementations under `utils/`. Create the optional directories as needed. Add new Nix files to the manifest explicitly. Treat all approved inputs as readable by other users of the machine. Keep credentials elsewhere.

For a new revision, review the public change and tests and update the submodule pointer deliberately. The export uses committed files even when your working files differ. Run the isolated regression test from the public checkout with `python3 templates/setup/test_export.py`.

## Start with shared preferences

The example starts with a small package list. For a larger selection see the [full profile](../../docs/profile.md#share-defaults-and-override-one-value). In the exported tree use `import ./utils/nix/workstation-defaults.nix` for the defaults and `import ./utils/nix/profile.nix` to render the merged choices. Combine the defaults, role and local machine settings with `nixpkgs.lib.recursiveUpdate`. Keep the receipt fields from `source.json`. Select the necessary software licenses and actual hardware locally. No host needs to read another setup repository.

## Agent previews

After committing the example and its pinned submodule, use
`just agents-catalog aarch64-darwin > catalog.json` in a private directory,
or choose `x86_64-linux`. Inspect the file with
`just agents list roles --from catalog.json`. The same selection is available
through `just agents-diff`, `just agents-skills` and `just agents-connections` with
the platform as their argument. These compare with the local user, even if
the target platform differs. A review finding gives exit status 1. No agent
is started. Do not commit the generated catalog.


## Read the selected tool environment

Start with `just plan`. To build the documentation and command index for the local platform from the committed export, run these commands. This can build the selected tools too.

```sh
folder=$(python3 systems/export.py)
system=$(nix eval --impure --raw --expr builtins.currentSystem)
library=$(nix build --no-link --no-update-lock-file --print-out-paths "path:$folder#documentation.$system")
just tools --from "$library/catalog.json" --groups
just tools --from "$library/catalog.json" --commands rg
just tools --from "$library/catalog.json" --docs ripgrep
```

For a package with a fixed input, `nix build --no-link --no-update-lock-file --print-out-paths "path:$folder#packageInputs.$system.ripgrep"` retrieves that input without installing it. It may be a source tree, source tarball or binary release. See the [environment guide](../../docs/environment.md) for examples.
