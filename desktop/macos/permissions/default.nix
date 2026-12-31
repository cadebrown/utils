{ pkgs }:
pkgs.stdenvNoCC.mkDerivation {
  pname = "workstation-permissions";
  version = "1.0.0";
  dontUnpack = true;
  nativeBuildInputs = [ pkgs.makeWrapper ];
  installPhase = ''
    runHook preInstall
    mkdir -p "$out/bin" "$out/share/workstation-permissions"
    cp ${./manifest.json} "$out/share/workstation-permissions/manifest.json"
    cp ${./permissions.py} "$out/share/workstation-permissions/permissions.py"
    makeWrapper ${pkgs.python3}/bin/python3 "$out/bin/workstation-permissions" \
      --add-flags "-I -B -S $out/share/workstation-permissions/permissions.py"
    runHook postInstall
  '';
  meta = {
    description = "Inspect macOS app metadata and print feature-specific permission checks";
    mainProgram = "workstation-permissions";
    platforms = pkgs.lib.platforms.darwin;
  };
}
