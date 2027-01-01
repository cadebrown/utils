{ pkgs, unityChannel ? "stable" }:
let
  # Use the same pins, signatures, duplicate detection and receipt checks as
  # the installer. The verifier does not depend on the installation media.
  verifier = builtins.head (import ../../desktop/macos/managed-apps/portfolio.nix {
    inherit pkgs unityChannel;
    select = [ "fl-studio" "unity-editor" "unity-hub" ];
  }).packages;
in
pkgs.writeShellApplication {
  name = "studio-inspect";
  text = ''
    export STUDIO_VERIFIER=${verifier}/bin/workstation-mac-apps
    exec ${pkgs.python3}/bin/python3 -IB ${./inspect_studio.py} "$@"
  '';
  meta = {
    description = "Inspect FL Studio resources and plan native exports or Unity tests without opening a project";
    platforms = [ "aarch64-darwin" ];
  };
}
