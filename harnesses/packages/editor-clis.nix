# Track the independent clients already selected by the workstation.
# Keep nixpkgs packaging and prefer an equal or newer upstream release.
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
  grok = "1.0.122";
  cursor = "2026.12.29-c9d2c23";
  cursorSource = target: hash: pkgs.fetchurl {
    inherit hash;
    url = "https://downloads.cursor.com/lab/${cursor}/${target}/agent-cli-package.tar.gz";
  };
  cursorSources = {
    aarch64-darwin = cursorSource "darwin/arm64" "sha256-sbzLnnP0Dtr2jnyT/semg9NSfg/QIGDMHnejhFknCXE=";
    x86_64-linux = cursorSource "linux/x64" "sha256-ZKZpORm4UAP4r12pSFzS5qscHe1F+Lpy+inu5lvrz1Y=";
  };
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
  grok-build = newer "grok-build" grok (_: {
    src = pkgs.fetchurl {
      url = "https://x.ai/cli/grok-${grok}-${if mac then "macos-aarch64" else "linux-x86_64"}";
      hash = if mac then "sha256-CoGaiBjQ+hfDu6hh63M+TZKZhzCvLHhr2eYWvYUB/Tk="
        else "sha256-oTz3iSVWK/2YUX8nJnXXNfaIG0mDykCGK8id7o+eh/M=";
    };
  });
  cursor-cli = newer "cursor-cli" "0-unstable-2026-12-29" (old: {
    src = cursorSources.${system};
    passthru = old.passthru // { sources = cursorSources; };
    postInstall = (old.postInstall or "") + ''
      test -x "$out/bin/cursor-agent"
      test "$out/bin/cursor-agent" -ef "$out/share/cursor-agent/cursor-agent"
    '';
  });
  antigravity-cli = newer "antigravity-cli" agy (old: {
    src = pkgs.fetchurl agySources.platforms.${system}.${host.libc};
    passthru = old.passthru // { sources = agySources; };
  });
}
