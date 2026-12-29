{ pkgs, vendor ? import ./vendor.nix }:
let
  lib = pkgs.lib;
  system = pkgs.stdenv.hostPlatform.system;
in
assert builtins.elem system [ "aarch64-darwin" "x86_64-linux" ] || throw "Rex: unsupported platform ${system}";
if system == "aarch64-darwin" then
  pkgs.stdenvNoCC.mkDerivation {
    pname = "rex-app";
    version = "1.0.2";
    src = pkgs.fetchurl {
      url = "https://blob.superlogical.com/public/rex-app/stable-arm64/Rex-1.0.2-2522.dmg";
      hash = "sha256-zwgoOQORv2MeWzYkrB+Oejk2p0EWSqjVutqROpzsNtQ=";
    };
    nativeBuildInputs = [ pkgs.undmg ];
    sourceRoot = ".";
    # Do not rewrite signed app binaries or their nested helpers.
    dontFixup = true;
    installPhase = ''
      runHook preInstall
      mkdir -p "$out/Applications" "$out/bin"
      cp -R Rex.app "$out/Applications/"
      cli="$out/Applications/Rex.app/Contents/Helpers/Rex Server.rex/Contents/MacOS/rex"
      test -x "$cli"
      ln -s "$cli" "$out/bin/rex"
      runHook postInstall
    '';
    meta = {
      description = "Rex terminal application";
      homepage = "https://www.superlogical.com/rex";
      license = lib.licenses.unfree;
      platforms = [ "aarch64-darwin" ];
      mainProgram = "rex";
    };
  }
else
  let
    # Use the vendor's maintained binary packaging, including loader, PAM,
    # terminfo, and OpenSSH guard. Supply this caller's nixpkgs to its flake.
    vendorFlake = import (vendor + "/flake.nix");
    nixpkgs = {
      inherit lib;
      __toString = _: toString pkgs.path;
    };
    outputs = vendorFlake.outputs { self = outputs; inherit nixpkgs; };
  in outputs.packages.${system}.rex
