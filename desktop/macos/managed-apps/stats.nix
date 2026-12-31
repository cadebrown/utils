# Preserve the vendor's signed application, helper, login item and widgets.
# Run test-stats.sh against the result before selecting it for a workstation.
{ pkgs }:
assert pkgs.stdenv.hostPlatform.system == "aarch64-darwin";
pkgs.stdenvNoCC.mkDerivation rec {
  pname = "stats";
  version = "3.1.6";
  src = pkgs.fetchurl {
    url = "https://github.com/exelban/stats/releases/download/v${version}/Stats.dmg";
    sha256 = "a6de60051f0d17b01f270c7813c9f2e79942e1dbf272b67c7a2504ba5dfd7026";
  };
  licenseFile = pkgs.fetchurl {
    url = "https://raw.githubusercontent.com/exelban/stats/v${version}/LICENSE";
    sha256 = "79a58cb749dcc8b569c432f92ed37cf05527e505e4de4999199aed22b6a6cbf8";
  };

  nativeBuildInputs = [ pkgs.undmg ];
  sourceRoot = ".";
  dontFixup = true;
  installPhase = ''
    runHook preInstall
    mkdir -p "$out/Applications" "$out/share/licenses/stats"
    cp -R Stats.app "$out/Applications/"
    cp "$licenseFile" "$out/share/licenses/stats/LICENSE"
    # Only the copied GUI bundle should start. Keep a second launcher off PATH.
    test -x "$out/Applications/Stats.app/Contents/MacOS/Stats"
    runHook postInstall
  '';

  meta = {
    description = "Stats macOS menu bar monitor, signed upstream release";
    homepage = "https://mac-stats.com/";
    changelog = "https://github.com/exelban/stats/releases/tag/v${version}";
    license = pkgs.lib.licenses.mit;
    sourceProvenance = [ pkgs.lib.sourceTypes.binaryNativeCode ];
    platforms = [ "aarch64-darwin" ];
    mainDarwinApp = "Stats.app";
  };
}
