{ pkgs, packageNames ? [ ], vendorClients ? [ ], registry ? builtins.fromJSON (builtins.readFile ./registry.json), ... }:
let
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
  packages = map (name: if name == "grok-build" then pkgs.lib.lowPrio pkgs.grok-build else pkgs.${name}) packageNames ++ [ inspector ]
    ++ import ./packages { inherit pkgs; enable = vendorClients; };
  files = { ".config/agents/harnesses.json" = builtins.toJSON registry; }
    // pkgs.lib.optionalAttrs (builtins.elem "devin" vendorClients) {
      ".config/setup/desired/devin-settings.json" = builtins.toJSON { auto_update = false; } + "\n";
    };
}
