{ lib, rustPlatform, cf }:

rustPlatform.buildRustPackage {
  pname = "cf-inventory";
  version = (builtins.fromTOML (builtins.readFile ./Cargo.toml)).package.version;
  src = lib.fileset.toSource {
    root = ./.;
    fileset = lib.fileset.unions [ ./Cargo.toml ./Cargo.lock ./src ];
  };
  cargoLock.lockFile = ./Cargo.lock;
  env.CF_INVENTORY_CLI = lib.getExe' cf "cf";
  postCheck = ''
    cargo run --quiet --offline --locked -- check
  '';
  postInstall = ''
    install -Dm644 ${./README.md} "$out/share/doc/cf-inventory/README.md"
  '';
  meta = {
    description = "Inspect the installed Cloudflare command catalog and check API routes offline";
    mainProgram = "cf-inventory";
    platforms = lib.platforms.unix;
  };
}
