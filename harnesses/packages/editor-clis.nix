# Track the independent clients already selected by the workstation.
# Keep platform pins explicit. The unified terminal has a separate release feed.
{ pkgs }:
let
  inherit (pkgs) lib;
  host = pkgs.stdenv.hostPlatform;
  inherit (host) system;
  mac = system == "aarch64-darwin";
  newer = name: version: attrs:
    let base = pkgs.${name};
    in if lib.versionAtLeast base.version version then base
       else base.overrideAttrs (old: { inherit version; } // attrs old);
  agy = "1.6.7";
  archive = suffix: hash: {
    inherit hash;
    url = "https://storage.googleapis.com/antigravity-public/antigravity-cli/${agy}-6098544143237120/${suffix}";
  };
  agySources = {
    version = agy;
    platforms.aarch64-darwin.libSystem = archive "darwin-arm/cli_mac_arm64.tar.gz"
      "sha512-CavKE1UBOybMenEb0FjFohMY5LoaLync71abs5AeV2CI87zcwwoNaA5DzkGarZ2zNtiSJlgriXkwxXDqaKdYUg==";
    platforms.x86_64-linux.glibc = archive "linux-x64/cli_linux_x64.tar.gz"
      "sha512-LeIVUNjuv5iyHnxbu0MNrezj3GahrgIcqz/uqy/kK3b8Vyn0RvTXFY9kUiUDS3hGXcvbzaS3yrIFAHRN5Y+6aw==";
  };
in lib.optionalAttrs (mac || (system == "x86_64-linux" && host.libc == "glibc")) {
  grok-build = import ./grok-unified.nix { inherit pkgs; };
  antigravity-cli = newer "antigravity-cli" agy (old: {
    src = pkgs.fetchurl agySources.platforms.${system}.${host.libc};
    passthru = old.passthru // { sources = agySources; };
  });
}
