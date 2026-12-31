# Polars' macOS release ships the runtime with its own allocator. The
# dynamically linked jemalloc in the source package also exports C++ new
# and delete into this process. Loading the scientific stack can then crash.
{ pkgs, python }:
let
  inherit (python.pkgs) buildPythonPackage;
  version = "1.44.2";
  wheel = pname: url: sha256: dependencies: checks: buildPythonPackage {
    inherit pname version dependencies;
    format = "wheel";
    src = pkgs.fetchurl { inherit url sha256; };
    pythonImportsCheck = checks;
    meta = {
      description = "Polars DataFrame library for Apple silicon";
      homepage = "https://pola.rs/";
      license = pkgs.lib.licenses.mit;
      platforms = [ "aarch64-darwin" ];
      sourceProvenance = [ pkgs.lib.sourceTypes.binaryNativeCode ];
    };
  };
  runtime = wheel "polars-runtime-32"
    "https://files.pythonhosted.org/packages/c2/e0/f3dc93fce4b4e99370db6a89001a1b8d3c606e3560d0d91dda809d6c6324/polars_runtime_32-1.44.2-cp310-abi3-macosx_11_0_arm64.whl"
    "e0fd43720c8222ae39919c8ff891636d53b352706087120e62f83544dd3ff782"
    [] [ "_polars_runtime_32" ];
in
assert pkgs.stdenv.hostPlatform.system == "aarch64-darwin";
wheel "polars"
  "https://files.pythonhosted.org/packages/51/6d/3014112c7f717d1253223faa13b6db3ac3a64ed00ab2a3bc1b942bc9cdd4/polars-1.44.2-py3-none-any.whl"
  "1bb331f17a40d9d931101533dcd33637b66edc61eb377b07020dac16a0f0377b"
  [ runtime ] [ "polars" ]
