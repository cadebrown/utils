{ pkgs }:
pkgs.stdenv.mkDerivation {
  pname = "workstation-defaults";
  version = "1.0.0";
  src = ./Preferences.swift;
  dontUnpack = true;
  nativeBuildInputs = [ pkgs.swift ];
  buildPhase = ''
    swiftc "$src" -o workstation-defaults
  '';
  installPhase = ''
    mkdir -p "$out/bin"
    cp workstation-defaults "$out/bin/"
  '';
  doCheck = true;
  checkPhase = ''
    ./workstation-defaults self-test
  '';
  meta.platforms = pkgs.lib.platforms.darwin;
}
