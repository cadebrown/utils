# Optional vendor clients

`import ./harnesses/packages { inherit pkgs; enable = [ "kimi" "devin" ]; }` returns packages only for the explicit IDs. The default is empty. Unknown IDs and systems other than `aarch64-darwin` and `x86_64-linux` fail evaluation. No account or configuration is created. Packages fetch fixed version artifacts at build time.

- **Kimi Code 2.10.2**: [vendor manifest](https://code.kimi.ai/kimi-code/binaries/2.10.2/manifest.json), [source and MIT license](https://github.com/MoonshotAI/kimi-code). The wrapper sets `KIMI_CODE_NO_AUTO_UPDATE=1`; the [2.10.2 documentation](https://github.com/MoonshotAI/kimi-code/blob/%40moonshot-ai%2Fkimi-code%402.10.2/docs/en/configuration/env-vars.md) says this disables update preflight, including checks and background installation. The current vendor documentation says newer versions may still check minimum required versions, so recheck this behavior when updating. The vendor [warns](https://github.com/MoonshotAI/kimi-code) that reinstalling and running some versions may remove the installer's `.bak` rollback copy; preserve backups outside that location before use. The binary requires macOS 13.5+ or glibc Linux. This package does not use the vendor installer or modify PATH itself.
- **Devin CLI 3000.18.13**: [versioned manifest](https://static.devin.ai/cli/3000.18.13/manifest.json), [vendor installation instructions](https://docs.devin.ai/cli). Proprietary; the package is marked unfree and requires explicit Nixpkgs unfree permission. Its archive includes companion tools and documentation. The vendor documents background automatic updates as enabled by default for self-managed installations; do not assume Nix alone disables them. To opt out, review and merge the following into `~/.config/devin/config.json`, without replacing other settings:

  ```json
  { "auto_update": false }
  ```

  The vendor documents that this still checks for releases and manual updates remain available. Selecting the package generates a preview for `setup agents diff`. The reviewed setting is applied only by an explicit `setup agents apply`. Account and service terms apply. Interactive client use can contact its provider.

The vendor binaries are executable third-party code; the fixed hashes verify exact bytes, not behavior. Linux runtime and companion integration should be verified on a Linux host before relying on them. Update by reviewing new vendor manifests and replacing both the version and platform hashes; never run a vendor installer as a login hook.

Evaluate the focused checks with `nix eval --impure --expr 'let f = builtins.getFlake (toString ./.); pkgs = import f.inputs.nixpkgs { system = "aarch64-darwin"; config.allowUnfree = true; }; in import ./harnesses/packages/test.nix { inherit pkgs; }'` from the repository root. Substitute `x86_64-linux` to check selection evaluation for Linux. These checks do not build or run either client.
