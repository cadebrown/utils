# The official Apple silicon release keeps Lean's own LLVM and Lake support
# files beside the executable. Do not patch or strip the vendor's binaries.
{ pkgs }:
let
  inherit (pkgs) lib;
  version = "4.37.1";
in
assert pkgs.stdenv.hostPlatform.system == "aarch64-darwin";
pkgs.stdenvNoCC.mkDerivation {
  pname = "lean4-bin";
  inherit version;
  src = pkgs.fetchurl {
    url = "https://github.com/leanprover/lean4/releases/download/v${version}/lean-${version}-darwin_aarch64.tar.zst";
    hash = "sha256-DfYSOvf8dWvZ9WiK/r9wDxv2QS2ZflgbJ+NBr7RcinU=";
  };
  nativeBuildInputs = [ pkgs.zstd ];
  dontUnpack = true;
  dontBuild = true;
  dontFixup = true;
  installPhase = ''
    set -o pipefail
    mkdir -p "$out"
    zstd --single-thread -dc "$src" | tar -xf - --strip-components=1 -C "$out"
  '';
  doInstallCheck = true;
  installCheckPhase = ''
    export HOME="$TMPDIR/home"
    export LEAN_NUM_THREADS=1
    mkdir -p "$HOME"
    "$out/bin/lean" --version | grep -F "version ${version},"
    "$out/bin/lake" --version | grep -F "${version}"
    echo 'import Std' > Example.lean
    echo 'example (n : Nat) : n + 0 = n := rfl' >> Example.lean
    "$out/bin/lean" -j1 -o Example.olean Example.lean
    test -s Example.olean
  '';
  meta = {
    description = "Lean theorem prover and Lake for Apple silicon";
    homepage = "https://lean-lang.org/";
    changelog = "https://github.com/leanprover/lean4/releases/tag/v${version}";
    license = lib.licenses.asl20;
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
    mainProgram = "lean";
    platforms = [ "aarch64-darwin" ];
  };
}
