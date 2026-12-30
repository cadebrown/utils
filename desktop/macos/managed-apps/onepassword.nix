# Candidate bundle, CLI, and separate installer for review. No activation.
{ pkgs }:
let
  version = "8.12.50";
  gui = pkgs._1password-gui.overrideAttrs (_: {
    inherit version;
    src = pkgs.fetchurl {
      url = "https://downloads.1password.com/mac/1Password-${version}-aarch64.zip";
      sha256 = "718ad004bc9047e5f09b3e3ef0133ffb0ed0195f2504003f6324c9b80a2055f3";
    };
  });
  installer = pkgs.fetchurl {
    # Vendor's managed installer endpoint is mutable; hash mismatch fails closed.
    url = "https://downloads.1password.com/mac/1Password.pkg";
    sha256 = "1aa5d4e2963896fae76b842b4ff9453a95252db9af081a1f772c972daa0b84a6";
  };
in
assert pkgs.stdenv.hostPlatform.system == "aarch64-darwin";
{
  inherit gui installer;
  managed = pkgs.runCommand "1password-installer-${version}" {
    inherit version;
    pname = "1password-installer";
    src = installer;
    meta = {
      description = "Signed installer for a single, administrator-updated app in /Applications";
      homepage = "https://support.1password.com/deploy-1password/";
      platforms = [ "aarch64-darwin" ];
      license = pkgs.lib.licenses.unfree;
      sourceProvenance = [ pkgs.lib.sourceTypes.binaryNativeCode ];
    };
  } ''
    mkdir -p "$out/share/1password"
    ln -s "$src" "$out/share/1password/1Password.pkg"
  '';
  cli = pkgs._1password-cli;
  versions = { gui = gui.version; cli = pkgs._1password-cli.version; };
}
