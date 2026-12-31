# Keep the signed app and its matching control client in a single output.
# The Nixpkgs recipe uses bsdtar to preserve Apple's bundle metadata.
{ pkgs }:
let
  version = "0.9.7";
in
assert pkgs.stdenv.hostPlatform.system == "aarch64-darwin";
assert pkgs.lib.versionAtLeast version pkgs.omniwm.version
  || throw "Review the newer OmniWM in Nixpkgs before changing the IPC version";
pkgs.omniwm.overrideAttrs (_: {
  inherit version;
  src = pkgs.fetchurl {
    url = "https://github.com/OmniNull/OmniWM/releases/download/v${version}/OmniWM-v${version}.zip";
    sha256 = "133cce1246ba6253ff3698140a23fd1efb7db480361724136fc9328e1dde7808";
  };
})
