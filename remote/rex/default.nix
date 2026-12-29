{ pkgs, enable ? false, package ? null, vendor ? import ./vendor.nix, ... }:
let
  system = pkgs.stdenv.hostPlatform.system;
  rex = if package != null then package else import ./package.nix { inherit pkgs vendor; };
in
assert !enable || builtins.elem system [ "aarch64-darwin" "x86_64-linux" ] || throw "Rex: unsupported platform ${system}";
{
  packages = if enable then [ rex ] else [];
  files = {};
  # Import this module and merge these settings into Home Manager on Linux.
  # Keeping the module separate avoids activating a service through a profile.
  homeManager = if enable && system == "x86_64-linux" then {
    imports = [ (import (vendor + "/home-manager-module.nix") {
      packages.${system}.rex = rex;
    }) ];
    programs.rex = { enable = true; package = rex; sshGuard = false; };
    services.rex = { enable = true; package = rex; tailscale.enable = false; extraListen = []; };
  } else {};
}
