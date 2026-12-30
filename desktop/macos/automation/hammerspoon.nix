# Preserve the signed application bundle, including framework symlinks.
{ pkgs }:
pkgs.stdenvNoCC.mkDerivation (final: {
  pname = "hammerspoon";
  version = "1.1.1";
  src = pkgs.fetchurl {
    url = "https://github.com/Hammerspoon/hammerspoon/releases/download/${final.version}/Hammerspoon-${final.version}.zip";
    hash = "sha256-EbsckPr1Qn83x71P5+q5d0rkPh1csCDFswiNrDKEnvo=";
  };
  dontUnpack = true;
  dontFixup = true;
  installPhase = ''
    mkdir -p "$out/Applications" "$out/bin"
    ${pkgs.libarchive}/bin/bsdtar -xf "$src" -C "$out/Applications" Hammerspoon.app
    test -x "$out/Applications/Hammerspoon.app/Contents/Frameworks/hs/hs"
    ln -s "$out/Applications/Hammerspoon.app/Contents/Frameworks/hs/hs" "$out/bin/hs"
  '';
  meta = {
    homepage = "https://www.hammerspoon.org/";
    platforms = pkgs.lib.platforms.darwin;
    license = pkgs.lib.licenses.mit;
    sourceProvenance = [ pkgs.lib.sourceTypes.binaryNativeCode ];
  };
})
