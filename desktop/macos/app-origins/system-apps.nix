# Installer-backed apps keep their system paths. Follow the chosen package
# versions, including a staged installer that still needs manual adoption.
{ pkgs }:
let
  onepassword = import ../managed-apps/onepassword.nix { inherit pkgs; };
  vendor = import ../managed-apps { inherit pkgs; };
in pkgs.lib.optionals (pkgs.stdenv.hostPlatform.system == "aarch64-darwin") [
  {
    name = "1Password";
    id = "com.1password.1password";
    version = onepassword.versions.gui;
    team = "2BUA8C4S2C";
  }
  {
    name = "Tailscale";
    id = "io.tailscale.ipn.macsys";
    version = vendor.tailscale.version;
    team = "W5364U7YZB";
  }
]
