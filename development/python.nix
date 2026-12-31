{ pkgs, acceleration, standaloneHubCli ? false }:
let
  inherit (pkgs) lib python3;
  groups = import ./python/libraries.nix;
  names = lib.concatLists (builtins.attrValues groups);
  ps = python3.pkgs;
  select = name:
    if name == "torch" then ps.torch.override {
      cudaSupport = acceleration == "cuda";
      rocmSupport = false;
    } else if name == "polars" && pkgs.stdenv.hostPlatform.system == "aarch64-darwin"
      && ps.polars.version == "1.44.2" && python3.implementation == "cpython"
      && lib.versionAtLeast python3.pythonVersion "3.10"
    then import ./python/polars-darwin.nix { inherit pkgs; python = python3; }
    else ps.${name} or (throw "No Python ${python3.pythonVersion} package for ${name} on ${pkgs.stdenv.hostPlatform.system}");
  libraries = map select names;
in
assert lib.assertMsg (names == lib.unique names) "Duplicate Python library in the default selection";
{
  inherit groups names;
  package = python3.buildEnv.override {
    extraLibs = libraries;
    # The localML group owns these command wrappers. Keep huggingface_hub
    # importable without a second hf or tiny-agents on PATH.
    postBuild = lib.optionalString standaloneHubCli ''
      for program in ${ps.huggingface-hub}/bin/*; do
        if [ -x "$program" ] && [ -f "$program" ]; then
          unlink "$out/bin/$(basename "$program")"
        fi
      done
    '';
  };
}
