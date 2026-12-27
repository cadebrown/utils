{ pkgs }:
let
  inherit (pkgs) lib;
  manifest = builtins.fromTOML (builtins.readFile ../tools/setup/Cargo.toml);
in pkgs.rustPlatform.buildRustPackage {
  pname = "setup";
  inherit (manifest.package) version;
  src = lib.fileset.toSource {
    root = ../.;
    fileset = lib.fileset.unions [ ../Cargo.toml ../Cargo.lock ../tools/setup ];
  };
  cargoLock.lockFile = ../Cargo.lock;
  nativeCheckInputs = [ pkgs.git ];
  meta.mainProgram = "setup";
}
