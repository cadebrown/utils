{ pkgs, packageNames ? [ ], registry ? builtins.fromJSON (builtins.readFile ./registry.json), ... }:
let
  registryFile = pkgs.writeText "harness-registry.json" (builtins.toJSON registry);
  inspector = pkgs.writeShellApplication {
    name = "harness-inspect";
    runtimeInputs = [ pkgs.python3 ];
    text = ''
      export HARNESS_REGISTRY=${registryFile}
      exec python3 ${./harness_inspect.py} "$@"
    '';
  };
in
{
  packages = map (name: if name == "grok-build" then pkgs.lib.lowPrio pkgs.grok-build else pkgs.${name}) packageNames ++ [ inspector ];
  files = { ".config/agents/harnesses.json" = builtins.toJSON registry; };
}
