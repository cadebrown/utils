{ pkgs }:
assert pkgs.stdenv.hostPlatform.system == "aarch64-darwin";
pkgs.stdenvNoCC.mkDerivation rec {
  pname = "firefox-bin";
  version = "162.0.2";
  src = pkgs.fetchurl {
    url = "https://archive.mozilla.org/pub/firefox/releases/${version}/mac/en-US/Firefox%20${version}.dmg";
    sha256 = "ee89a010cdb8febbc9883fa48b690f5c301971a0ea40050920242a50bacb62e6";
  };
  nativeBuildInputs = [ pkgs.undmg ];
  sourceRoot = ".";
  dontFixup = true;
  installPhase = ''
    runHook preInstall
    mkdir -p "$out/Applications" "$out/bin"
    cp -R Firefox.app "$out/Applications/"
    ln -s "$out/Applications/Firefox.app/Contents/MacOS/firefox" "$out/bin/firefox"
    test -x "$out/bin/firefox"
    runHook postInstall
  '';
  meta = {
    description = "Mozilla Firefox official binary";
    homepage = "https://www.firefox.com/";
    license = pkgs.firefox-bin-unwrapped.meta.license;
    mainProgram = "firefox";
    platforms = [ "aarch64-darwin" ];
    sourceProvenance = [ pkgs.lib.sourceTypes.binaryNativeCode ];
  };
}
