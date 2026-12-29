{ pkgs }:
let
  inherit (pkgs) lib;
  manifest = builtins.fromTOML (builtins.readFile ../tools/setup/Cargo.toml);
in pkgs.rustPlatform.buildRustPackage {
  pname = "setup";
  inherit (manifest.package) version;
  src = lib.fileset.toSource {
    root = ../.;
    fileset = lib.fileset.unions [ ../Cargo.toml ../Cargo.lock ../tools/setup ../desktop/bindings.json ../desktop/rex-bindings.json ../desktop/guide.html ../harnesses/registry.json ];
  };
  cargoLock.lockFile = ../Cargo.lock;
  nativeCheckInputs = [ pkgs.git ];
  meta.mainProgram = "setup";
}
