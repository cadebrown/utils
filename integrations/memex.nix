{
  lib,
  stdenv,
  fetchurl,
  autoPatchelfHook,
  openssl,
}:
let
  targets = {
    aarch64-darwin = {
      suffix = "macos-arm64";
      hash = "sha256-PKAM9GnPJO9dW+SeoQ7PiWg0eL41wAaRcCQ0pbqCHHs=";
    };
    x86_64-linux = {
      suffix = "linux-x86_64";
      hash = "sha256-W7vm7D4Zoqv6jUecVpLjT5G/WUmdpaFy9MmekqU1KCM=";
    };
  };
  target = targets.${stdenv.hostPlatform.system};
  version = "0.43.5";
  homepage = "https://github.com/nicosuave/memex";
  licenseFile = fetchurl {
    url = "https://raw.githubusercontent.com/nicosuave/memex/v${version}/LICENSE";
    hash = "sha256-mlrAvA8pZ9MUprTWnlA6kGYLJO8UX8Rl2AtJkG3f0Rs=";
  };
in
stdenv.mkDerivation {
  pname = "memex";
  inherit version;
  src = fetchurl {
    url = "${homepage}/releases/download/v${version}/memex-${version}-${target.suffix}.tar.gz";
    inherit (target) hash;
  };
  sourceRoot = ".";
  dontStrip = true;
  nativeBuildInputs = lib.optional stdenv.hostPlatform.isLinux autoPatchelfHook;
  buildInputs = lib.optionals stdenv.hostPlatform.isLinux [ openssl stdenv.cc.cc.lib ];
  installPhase = ''
    runHook preInstall
    install -Dm755 memex "$out/bin/memex"
    install -Dm644 ${licenseFile} "$out/share/licenses/memex/LICENSE"
    runHook postInstall
  '';
  doInstallCheck = true;
  installCheckPhase = ''
    HOME="$TMPDIR" "$out/bin/memex" --version | grep -Fx "memex ${version}"
  '';
  meta = {
    inherit homepage;
    license = lib.licenses.mit;
    platforms = builtins.attrNames targets;
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
    mainProgram = "memex";
  };
}
