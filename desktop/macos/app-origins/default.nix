{ pkgs, systemApps ? [] }:
let
  inherit (pkgs) lib;
  args = lib.concatMap (pin:
    [ "--system-app" pin.name pin.id pin.version pin.team ]
    ++ lib.concatMap (label: [ "--secondary-path" label ]) (pin.secondaryPaths or [])
  ) systemApps;
in
pkgs.stdenv.mkDerivation {
  pname = "workstation-app-origins";
  version = "1.1.0";
  src = ./Origins.swift;
  dontUnpack = true;
  nativeBuildInputs = [ pkgs.swift pkgs.makeWrapper ];
  buildPhase = ''
    swiftc -parse-as-library "$src" -framework AppKit -framework Security -o app-origins
  '';
  doCheck = true;
  checkPhase = ''
    swiftc -parse-as-library -D TESTING "$src" ${./Test.swift} -framework AppKit -framework Security -o fixtures
    ./fixtures
  '';
  installPhase = ''
    mkdir -p "$out/bin" "$out/libexec"
    cp app-origins "$out/libexec/"
    makeWrapper "$out/libexec/app-origins" "$out/bin/workstation-app-origins" \
      --add-flags ${lib.escapeShellArg (lib.escapeShellArgs args)}
  '';
  meta = {
    description = "Compare selected macOS application bundles with installed and running copies";
    platforms = lib.platforms.darwin;
    mainProgram = "workstation-app-origins";
  };
}
