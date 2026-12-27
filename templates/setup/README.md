# Start your own private setup

Copy this directory into an empty private Git repository. Add the published utility repository as a Git submodule at `utils/` and commit the template and the gitlink together. The public project does not need access to your private checkout.

Use `just plan` with Git, Python 3, just and a flake-enabled Nix. It exports the explicit inputs listed in `systems/inputs.txt` at HEAD plus the pinned utils tree and evaluates two sample inventories. The command deletes only its temporary export when finished. No system settings change. Run `just status` with Rust even without Nix.

Keep operating-system inputs under `systems/`, service definitions under `infra/`, Markdown under `wiki/`, the private site under `web/` and portable implementations under `utils/`. Create the optional directories as needed. Add new Nix files to the manifest explicitly. Treat all approved inputs as readable by other users of the machine. Keep credentials elsewhere.

For a new revision, review the public change and tests and update the submodule pointer deliberately. The export uses committed files even when your working files differ. Run the isolated regression test from the public checkout with `python3 templates/setup/test_export.py`.
