# Compose a workstation

Each capability declares its packages and the files it owns relative to the user's home. The profile rejects duplicate file ownership. The top-level flake exposes a Rust package, a development shell, the profile function and an optional Home Manager module. The public example defaults to a broad selection of free software. Proprietary programs need explicit consumer choices.

## Inspect before applying

From a clean checkout with flake-enabled Nix, run `nix flake check --all-systems --no-build`. This evaluates both platform plans. It does not prove that the packages build or the settings work on a real machine. Run `nix build .#setup` for the CLI. There is no activation hook.

A small Home Manager selection looks like this, with the module imported separately from the public flake.

```nix
{
  workstation = {
    enable = true;
    profile = {
      enable = [ "shell" "git" "agents" "monitoring" ];
      host = "example";
      trusted = false;
      options.agents.packageNames = [ "codex" ];
    };
    excludedFiles = [ ".zshrc" ];
  };
}
```

Add one capability at a time when migrating an existing home. Home Manager does not force replacement of existing files. Check for parent directory symlinks and earlier managers before activation. Never link mutable application settings directly to an immutable store file. Review desired fields using `setup agents diff`. Only an explicit `setup agents apply` merges those values. The merge operates on user settings, independently of the system switch.

## What the profile records

The [environment index](environment.md) maps packaged commands, manuals and workflow skills back to the selected groups.

The selected package names, versions, source revision, optional timestamp and host flow into `~/.config/setup/inventory.json`. A package can supply many commands or none. Software with no independent version is tied to the profile revision. `setup tools --versions` reports the selection. An instrumented application or direct command check supplies runtime evidence.

The [agent review workflow](agents.md) separates selected tools, discovered paths and active clients. The generated environment and references guides live under `~/.config/agents/`. Their scope is the packages selected by this profile. Plugins, vendor installations, toolchain downloads and authentication remain separate. Skill discovery and permission support vary between clients.

## How the private consumer works

Start with the files in `templates/setup/`. Its export command takes only approved blobs from a committed private systems tree and the exact Git submodule commit. Keep source inputs free of secrets. Edit the shared implementation in the public checkout, validate the change and publish only after approval. Each consumer adopts an available revision at its own pace.
