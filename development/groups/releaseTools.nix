{ pkgs, ... }:
let
  # The upstream names shadow the SoX player and Ruby's package manager.
  # go-play runs a server even with -h. Keep both actions unambiguous.
  goUtilities = pkgs.symlinkJoin {
    inherit (pkgs.gotools) name pname version meta;
    paths = [ pkgs.gotools ];
    passthru.workstationReference = pkgs.gotools;
    postBuild = ''
      for tool in bundle play; do
        test -x "$out/bin/$tool"
        test ! -e "$out/bin/go-$tool"
        mv "$out/bin/$tool" "$out/bin/go-$tool"
      done
    '';
  };
in {
  description = "Release, dependency, assembly, WebAssembly, and Go analysis tools.";
  workflow = "Inspect Rust dependencies and licenses with cargo-audit, cargo-outdated, cargo-machete and cargo-about. Prepare releases with cargo-release and cargo-dist and inspect generated code with cargo-show-asm. Use wasm-pack and wasm-tools for WebAssembly, and govulncheck and staticcheck for Go analysis. Go's bundle and play commands are go-bundle and go-play. Start the latter only when a local playground server is wanted.";
  packages = with pkgs; [
    cargo-audit cargo-outdated cargo-edit cargo-release cargo-dist cargo-machete
    cargo-udeps cargo-show-asm cargo-criterion cargo-auditable cargo-about
    cargo-license cargo-geiger cargo-wasi wasm-pack wasm-tools wasm-bindgen-cli
    binaryen tinygo govulncheck go-tools goUtilities
  ];
  external = [ "Rust nightly toolchain for cargo-udeps and selected analysis workflows" ];
}
