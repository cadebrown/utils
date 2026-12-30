{ pkgs, packageNames ? [ ], vendorClients ? [ ], trusted ? false, withPreferences ? false, registry ? builtins.fromJSON (builtins.readFile ./registry.json), ... }:
let
  extra = import ../agents/power-clients.nix { inherit pkgs trusted; };
  macApps = pkgs.lib.optionalAttrs (pkgs.stdenv.hostPlatform.system == "aarch64-darwin") {
    code-cursor = import ../desktop/macos/managed-apps/cursor.nix { inherit pkgs; };
    antigravity-ide = import ../desktop/macos/managed-apps/antigravity-ide.nix { inherit pkgs; };
    inherit (import ../desktop/macos/managed-apps/source-bundles.nix { inherit pkgs; }) zed-editor;
  };
  client = name:
    if name == "grok-build" then pkgs.lib.lowPrio pkgs.grok-build
    else macApps.${name} or pkgs.${name};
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
    // (if withPreferences then extra.files else pkgs.lib.optionalAttrs (builtins.elem "devin" vendorClients) {
      ".config/setup/desired/devin-settings.json" = builtins.toJSON { auto_update = false; } + "\n";
    });
}
