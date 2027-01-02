{ pkgs }:
let
  inherit (pkgs) lib;
  manifest = builtins.fromTOML (builtins.readFile ../tools/setup/Cargo.toml);
in pkgs.rustPlatform.buildRustPackage {
  pname = "setup";
  inherit (manifest.package) version;
  src = lib.fileset.toSource {
    root = ../.;
    fileset = lib.fileset.unions [ ../Cargo.toml ../Cargo.lock ../tools/setup ../desktop/bindings.json ../desktop/rex-bindings.json ../desktop/workstation-bindings.json ../editors/openers ../desktop/guide.html ../harnesses/registry.json ../integrations/mcp-endpoints.json ../integrations/mcp-reserved.json ];
  };
  cargoLock.lockFile = ../Cargo.lock;
  nativeCheckInputs = [ pkgs.git pkgs.gawk ] ++ lib.optionals pkgs.stdenv.hostPlatform.isLinux [
    pkgs.xdg-utils pkgs.shared-mime-info pkgs.file pkgs.perlPackages.FileMimeInfo
  ];
  preCheck = lib.optionalString pkgs.stdenv.hostPlatform.isLinux ''
    export SETUP_TEST_XDG_DATA="${pkgs.shared-mime-info}/share"
  '';
  meta.mainProgram = "setup";
}
