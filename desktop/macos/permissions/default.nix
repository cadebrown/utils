{ pkgs, systemApps ? [] }:
let
  origins = import ../app-origins { inherit pkgs systemApps; };
  apps = builtins.fromJSON (builtins.readFile ./manifest.json);
  # Include every reviewed control as reference data. Only the selected
  # profile's own updates.nix result participates in activation.
  controls = import ../updates.nix {
    packages = builtins.concatMap (app: pkgs.lib.optional (app ? updatePackage) app.updatePackage)
      (builtins.attrValues apps.apps);
  };
in
pkgs.stdenvNoCC.mkDerivation {
  pname = "workstation-permissions";
  version = "1.1.0";
  dontUnpack = true;
  nativeBuildInputs = [ pkgs.makeWrapper ];
  installPhase = ''
    runHook preInstall
    share="$out/share/workstation-permissions"
    mkdir -p "$out/bin" "$share" "$out/share/doc/workstation-permissions"
    cp ${./manifest.json} "$share/manifest.json"
    cp ${pkgs.writeText "update-reference.json" (builtins.toJSON controls)} "$share/update-reference.json"
    cp ${./README.md} "$out/share/doc/workstation-permissions/README.md"
    cp ${../updates.md} "$out/share/doc/workstation-permissions/updates.md"
    substitute ${./permissions.py} "$share/permissions.py" \
      --replace-fail 'ORIGINS = None' 'ORIGINS = "${origins}/bin/workstation-app-origins"'
    makeWrapper ${pkgs.python3}/bin/python3 "$out/bin/workstation-permissions" \
      --add-flags "-I -B -S $share/permissions.py"
    runHook postInstall
  '';
  meta = {
    description = "Review macOS app permissions, signed copies and update controls";
    mainProgram = "workstation-permissions";
    platforms = pkgs.lib.platforms.darwin;
  };
}
