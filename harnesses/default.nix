{ pkgs, packageNames ? [ ], vendorClients ? [ ], trusted ? false, withPreferences ? false, pluginManifest ? null, opencodeModel ? null, opencodeEffort ? null, copilotEffort ? null, registry ? builtins.fromJSON (builtins.readFile ./registry.json), ... }:
let
  extra = import ../agents/power-clients.nix ({ inherit pkgs trusted; }
    // pkgs.lib.optionalAttrs (opencodeModel != null) { inherit opencodeModel; }
    // pkgs.lib.optionalAttrs (opencodeEffort != null) { inherit opencodeEffort; }
    // pkgs.lib.optionalAttrs (copilotEffort != null) { inherit copilotEffort; });
  macApps = pkgs.lib.optionalAttrs (pkgs.stdenv.hostPlatform.system == "aarch64-darwin") {
    code-cursor = import ../desktop/macos/managed-apps/cursor.nix { inherit pkgs; };
    antigravity-ide = import ../desktop/macos/managed-apps/antigravity-ide.nix { inherit pkgs; };
    inherit (import ../desktop/macos/managed-apps/source-bundles.nix { inherit pkgs; }) zed-editor;
  };
  platform = pkgs.stdenv.hostPlatform;
  linuxApps = pkgs.lib.optionalAttrs (platform.system == "x86_64-linux" && platform.libc == "glibc") {
    code-cursor = import ../editors/linux/cursor.nix { inherit pkgs; };
  };
  selected = macApps // linuxApps // import ./packages/editor-clis.nix { inherit pkgs; };
  client = name:
    let package = selected.${name} or pkgs.${name};
    in if name == "grok-build" then pkgs.lib.lowPrio package else package;
  registryFile = pkgs.writeText "harness-registry.json" (builtins.toJSON registry);
  inspector = pkgs.writeShellApplication {
    name = "harness-inspect";
    runtimeInputs = [ pkgs.python3 ];
    text = ''
      export HARNESS_REGISTRY=${registryFile}
      export SETUP_BIN=${import ../nix/cli.nix { inherit pkgs; }}/bin/setup
      exec python3 ${./harness_inspect.py} "$@"
    '';
  };
in
{
  packages = map client packageNames ++ [ inspector ]
    ++ import ./packages { inherit pkgs; enable = vendorClients; };
  sessionVariables = if withPreferences then extra.sessionVariables else {};
  files = { ".config/agents/harnesses.json" = builtins.toJSON registry; }
    // pkgs.lib.optionalAttrs (pluginManifest != null) {
      ".config/agents/plugin-policy.json" = builtins.toJSON pluginManifest + "\n";
    }
    // pkgs.lib.optionalAttrs (withPreferences && pkgs ? opencode) {
      ".config/setup/desired/opencode-major.json" =
        builtins.toJSON (pkgs.lib.toInt (pkgs.lib.versions.major pkgs.opencode.version)) + "\n";
    }
    // (if withPreferences then extra.files else pkgs.lib.optionalAttrs (builtins.elem "devin" vendorClients) {
      ".config/setup/desired/devin-settings.json" = builtins.toJSON { auto_update = false; } + "\n";
    });
}
