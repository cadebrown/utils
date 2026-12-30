{ pkgs }:
assert pkgs.stdenv.hostPlatform.system == "aarch64-darwin";
pkgs.stdenvNoCC.mkDerivation rec {
  pname = "antigravity-ide";
  version = "2.10.0";
  src = pkgs.fetchurl {
    url = "https://edgedl.me.gvt1.com/edgedl/release2/j0qc3/antigravity/stable/2.10.0-5643617398816768/darwin-arm/Antigravity%20IDE.zip";
    sha256 = "67efd77fb1883f59c56b54394155fb0c8116d4cc57419214a6bb43a77675d0dd";
  };
  nativeBuildInputs = [ pkgs.unzip ];
  sourceRoot = ".";
  dontFixup = true;
  installPhase = ''
    runHook preInstall
    mkdir -p "$out/Applications" "$out/bin"
    cp -R "Antigravity IDE.app" "$out/Applications/"
    ln -s "$out/Applications/Antigravity IDE.app/Contents/Resources/app/bin/antigravity-ide" "$out/bin/antigravity-ide"
    test -x "$out/bin/antigravity-ide"
    runHook postInstall
  '';
  meta = {
    description = "Antigravity IDE official binary";
    homepage = "https://antigravity.google/product/antigravity-ide";
    license = pkgs.lib.licenses.unfree;
    mainProgram = "antigravity-ide";
    platforms = [ "aarch64-darwin" ];
    sourceProvenance = [ pkgs.lib.sourceTypes.binaryNativeCode ];
  };
}
