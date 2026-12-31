# The stable 3.0.2 archive is arm64-only and keeps the Thaw 3 macOS 27 floor.
# Keep the channel's packaging and respect older major or newer release choices.
{ pkgs }:
let
  inherit (pkgs) thaw;
in
if pkgs.stdenv.hostPlatform.system != "aarch64-darwin" || thaw.version != "3.0.1"
then thaw
else thaw.overrideAttrs (final: _: {
  version = "3.0.2";
  src = pkgs.fetchurl {
    url = "https://github.com/thaw-app/Thaw/releases/download/${final.version}/Thaw_${final.version}.zip";
    hash = "sha256-hvUMbekGZDVQNpgwXXEXjvu4gNPNBTgDp88YHU3441A=";
  };
})
