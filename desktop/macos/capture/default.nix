{ pkgs, directory ? "~/Pictures/Screenshots", ... }:
let
  valid = builtins.isString directory
    && builtins.match "(/[^[:cntrl:]]*|~/[^[:cntrl:]]*)" directory != null
    && builtins.all (part: part != "." && part != "..") (builtins.split "/" directory);
  capture = pkgs.stdenv.mkDerivation {
    pname = "workstation-capture";
    version = "1.1.0";
    src = ./Capture.swift;
    dontUnpack = true;
    nativeBuildInputs = [ pkgs.swift pkgs.makeWrapper ];
    buildPhase = ''
      swiftc -parse-as-library "$src" -framework AppKit -framework ImageIO -o workstation-capture-bin
    '';
    doCheck = true;
    checkPhase = ''
      swiftc -parse-as-library -D TESTING "$src" ${./Test.swift} -framework AppKit -framework ImageIO -o capture-fixtures
      ./capture-fixtures
    '';
    installPhase = ''
      mkdir -p "$out/bin" "$out/libexec"
      cp workstation-capture-bin "$out/libexec/"
      makeWrapper "$out/libexec/workstation-capture-bin" "$out/bin/workstation-capture" \
        --add-flags ${pkgs.lib.escapeShellArg ("--directory " + pkgs.lib.escapeShellArg directory)}
    '';
  };
in
assert valid || throw "capture directory must be absolute or ~/ without control characters or dot segments";
{
  packages = [ capture ];
  files = {};
  homeManager = { ... }: {};
}
