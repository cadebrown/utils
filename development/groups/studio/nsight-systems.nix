{ pkgs }:
let
  version = "2026.6.1.251-39333969";
  image = pkgs.fetchurl {
    url = "https://developer.nvidia.com/downloads/assets/tools/secure/nsight-systems/2026_6/nsightsystems-macos-arm64-public-${version}.dmg";
    hash = "sha256-c8mSVZ8H0BRqOAdxGxsDBB0PBGMBsmaIuokjz1IV/As=";
  };
in
import ./signed-dmg.nix {
  inherit pkgs version image;
  name = "nvidia-nsight-systems";
  command = "setup-nsight-systems";
  appName = "NVIDIA Nsight Systems.app";
  appVersion = "2026.6.1";
  tool = "nsys";
  executable = "nsys";
  cdhash = "cbbb3c20400c262c35899567fd2246f328a21b55";
  meta = {
    description = "Nsight Systems for macOS, signed image and verified CLI";
    homepage = "https://developer.nvidia.com/nsight-systems";
    license = pkgs.lib.licenses.unfree;
    platforms = [ "aarch64-darwin" ];
    sourceProvenance = [ pkgs.lib.sourceTypes.binaryNativeCode ];
  };
}
