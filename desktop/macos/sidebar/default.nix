{ pkgs }:
pkgs.stdenv.mkDerivation {
  pname = "workstation-finder-favorites";
  version = "0.1.0";
  src = ./.;
  nativeBuildInputs = [ pkgs.swift pkgs.makeWrapper ];
  buildPhase = ''
    runHook preBuild
    swiftc Sidebar.swift -o sidebar-bookmarks
    runHook postBuild
  '';
  installPhase = ''
    runHook preInstall
    mkdir -p "$out/bin" "$out/libexec"
    cp sidebar-bookmarks "$out/libexec/"
    makeWrapper ${pkgs.python3}/bin/python3 "$out/bin/workstation-finder-favorites" \
      --add-flags "$out/libexec/sidebar.py" \
      --set WORKSTATION_SIDEBAR_HELPER "$out/libexec/sidebar-bookmarks"
    cp sidebar.py "$out/libexec/"
    runHook postInstall
  '';
  meta.platforms = pkgs.lib.platforms.darwin;
}
