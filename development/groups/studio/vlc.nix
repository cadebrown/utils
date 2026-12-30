{ pkgs }:

assert pkgs.stdenv.hostPlatform.system == "aarch64-darwin";
import ./signed-dmg.nix {
  inherit pkgs;
  name = "vlc";
  version = "3.0.24";
  appName = "VLC.app";
  appVersion = "3.0.24";
  tool = "vlc";
  executable = "VLC";
  cdhash = "1563deeb28ba5b40401ae637cc90d5352868073d";
  image = pkgs.fetchurl {
    url = "https://download.videolan.org/videolan/vlc/3.0.24/macosx/vlc-3.0.24-arm64.dmg";
    hash = "sha256-ZKidk83TCw6XExdD4kY3PbgtaCbqiC0mXUbXSxNtorc=";
  };
  meta = {
    description = "Signed VLC Apple silicon disk image and explicit copy command";
    homepage = "https://www.videolan.org/vlc/";
    license = pkgs.lib.licenses.lgpl21Plus;
    platforms = [ "aarch64-darwin" ];
    sourceProvenance = [ pkgs.lib.sourceTypes.binaryNativeCode ];
  };
}
