{ lib, stdenvNoCC, fetchurl, undmg }:

stdenvNoCC.mkDerivation {
  pname = "spotify";
  version = "1.3.14.3042";

  # The vendor URL moves to new releases; the fixed hash prevents silent upgrades.
  src = fetchurl {
    url = "https://download.scdn.co/SpotifyARM64.dmg";
    hash = "sha256-wQxHrI8XAaA3W2ogIptM2uVkZ9hnR3cau7UyWh0mhPI=";
  };

  nativeBuildInputs = [ undmg ];
  sourceRoot = ".";
  dontFixup = true;
  installPhase = ''
    runHook preInstall
    mkdir -p "$out/Applications"
    cp -R Spotify.app "$out/Applications/"
    runHook postInstall
  '';

  meta = {
    description = "Spotify's signed Apple silicon desktop application";
    homepage = "https://www.spotify.com/download/mac/";
    license = lib.licenses.unfree;
    platforms = [ "aarch64-darwin" ];
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
  };
}
