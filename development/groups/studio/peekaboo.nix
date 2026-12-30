{ pkgs }:
let
  version = "4.11.1";
  base = "https://github.com/openclaw/Peekaboo/releases/download/v${version}";
in
pkgs.stdenvNoCC.mkDerivation {
  pname = "peekaboo";
  inherit version;
  app = pkgs.fetchurl {
    url = "${base}/Peekaboo-${version}.app.zip";
    hash = "sha256-AbsrbH7Ox4TBRqe4MvJFSSNcaqBTl+HiQgW4gq3Wl+4=";
  };
  cli = pkgs.fetchurl {
    url = "${base}/peekaboo-macos-arm64.tar.gz";
    hash = "sha256-n4W+jsISn2ybt9HyzVTzAjxLdIlzHqAFG9OXYmP/f+Q=";
  };
  dontUnpack = true;
  dontFixup = true;
  nativeBuildInputs = [ pkgs.unzip ];
  installPhase = ''
    runHook preInstall
    mkdir -p "$out/Applications" "$out/libexec" "$out/bin"
    unzip -q "$app" -d "$out/Applications"
    tar -xzf "$cli" -C "$out/libexec"
    ln -s "$out/libexec/peekaboo-macos-arm64/peekaboo" "$out/bin/peekaboo"
    test -x "$out/Applications/Peekaboo.app/Contents/MacOS/Peekaboo"
    test -x "$out/bin/peekaboo"
    runHook postInstall
  '';
  meta = {
    homepage = "https://github.com/openclaw/Peekaboo";
    license = pkgs.lib.licenses.mit;
    mainProgram = "peekaboo";
    platforms = [ "aarch64-darwin" ];
    sourceProvenance = [ pkgs.lib.sourceTypes.binaryNativeCode ];
  };
}
