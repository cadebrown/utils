{ lib, stdenvNoCC, fetchurl }:
let
  targets = {
    aarch64-darwin = {
      directory = "macos_silicon";
      hash = "sha256-opM0HOKm5L3n3eA6uff5TkoZgbdXjpASOGTqniLOcRc=";
    };
    x86_64-linux = {
      directory = "linux";
      hash = "sha256-DfUjBIlJinOYP94/FnEGjoAb7iHvk/xk3G4YbJAvAVA=";
    };
  };
  target = targets.${stdenvNoCC.hostPlatform.system};
  version = "1.0.24.1047115588";
  # Google publishes moving URLs. Pin the content of all three assets together.
  asset = file: hash: fetchurl {
    url = "https://dl.google.com/workspace-cli/${file}";
    inherit hash;
  };
  guide = asset "README.md" "sha256-HqxwE6uj6rMWKbMpmRJKMwZHdo1jgUnvnhj1aS1hDsk=";
  notices = asset "NOTICES.txt" "sha256-yVdNBVfwm3q+tX80FXtZoAqH4ZIk8KwV6kz2cuu9bnQ=";
in
stdenvNoCC.mkDerivation {
  pname = "gwscli";
  inherit version;
  src = asset "${target.directory}/gwscli" target.hash;
  dontUnpack = true;
  dontStrip = true;
  installPhase = ''
    runHook preInstall
    install -Dm755 "$src" "$out/bin/gwscli"
    install -Dm644 ${guide} "$out/share/doc/gwscli/README.md"
    install -Dm644 ${notices} "$out/share/doc/gwscli/NOTICES.txt"
    runHook postInstall
  '';
  doInstallCheck = true;
  installCheckPhase = ''
    runHook preInstallCheck
    export HOME="$TMPDIR"
    "$out/bin/gwscli" version | grep -Fx "gwscli version ${version}"
    # Service schemas are discovered over the network by test.sh --google.
    "$out/bin/gwscli" help > "$TMPDIR/services.txt"
    grep -Eq '^[[:space:]]+drive[[:space:]]+' "$TMPDIR/services.txt"
    test -s "$out/share/doc/gwscli/README.md"
    test -s "$out/share/doc/gwscli/NOTICES.txt"
    runHook postInstallCheck
  '';
  meta = {
    homepage = "https://developers.google.com/workspace/guides/workspace-cli";
    license = lib.licenses.unfree;
    platforms = builtins.attrNames targets;
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
    mainProgram = "gwscli";
  };
}
