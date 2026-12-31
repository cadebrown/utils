_: prev:
let
  inherit (prev) lib;
in lib.optionalAttrs (prev.stdenv.hostPlatform.system == "aarch64-darwin") {
  # Keep the app and every generated command on the same IPC protocol.
  omniwm = import ../desktop/macos/managed-apps/omniwm.nix { pkgs = prev; };
  sv-lang = import ./slang-darwin.nix prev;
  pocketsphinx = import ./groups/pocketsphinx-darwin.nix { inherit (prev) lib pocketsphinx; };
  # The CRS completion sort subtracts two products. On arm64, a fused
  # multiply-subtract can round them differently even for identical inputs.
  # Compare the two areas directly. Keep GDAL's full completion test suite.
  gdal = prev.gdal.overrideAttrs (old: lib.optionalAttrs (old.version == "3.13.4") {
    patches = (old.patches or []) ++ [ ./gdal-crs-comparison.patch ];
  });

  # Empty-envelope tests check for floating-point exceptions on Apple silicon.
  geos = prev.geos.overrideAttrs (old: prev.lib.optionalAttrs (old.version == "3.14.1") {
    version = "3.14.2";
    src = prev.fetchFromGitHub {
      owner = "libgeos";
      repo = "geos";
      tag = "3.14.2";
      hash = "sha256-xVQyKC7X+mORragHClyL/6MplbMY6tZnM8ZdTa+e8GI=";
    };
    env = (old.env or {}) // { NIX_CFLAGS_COMPILE = "-ffp-model=strict"; };
  });

  # The bindings use find_package(Python3), so the old PYTHON_LIBRARIES
  # variable leaves the SWIG extension unlinked on Mach-O.
  libftdi1 = prev.libftdi1.overrideAttrs (old: lib.optionalAttrs (old.version == "1.6rc1") {
    postPatch = old.postPatch + ''
      substituteInPlace python/CMakeLists.txt \
        --replace-fail PYTHON_LIBRARIES Python3_LIBRARIES
    '';
    postInstallCheck = (old.postInstallCheck or "") + ''
      PYTHONPATH="$out/${prev.python3.sitePackages}" ${prev.python3.interpreter} -B -s -c 'import ftdi1'
    '';
  });

  # GSL 4.2.2 treats new Clang 23 lifetime diagnostics as errors. Use the
  # previous compiler for this header library and its complete unit tests.
  microsoft-gsl = if prev.microsoft-gsl.version == "4.2.2"
    then prev.microsoft-gsl.override { stdenv = prev.llvmPackages_22.stdenv; }
    else prev.microsoft-gsl;

  # The source binding assumes that Py_ssize_t and SuiteSparse's int64_t
  # have the same C type. The arm64 release bundles its matching native stack.
  pythonPackagesExtensions = prev.pythonPackagesExtensions ++ [
    (py: old: {
      cvxopt = if old.cvxopt.version == "1.3.3" && builtins.elem "cp314" py.python.pythonABITags then
        py.buildPythonPackage {
          inherit (old.cvxopt) pname version;
          format = "wheel";
          src = prev.fetchurl {
            url = "https://files.pythonhosted.org/packages/bb/c8/399a07a392b611b2e909fb99fae337380929057a6a5221eb015be83327d1/cvxopt-1.3.3-cp314-cp314-macosx_15_0_arm64.whl";
            sha256 = "7e1e33b442bc97241d904e912ce047838aaa974957d92d7918a4567075abac41";
          };
          nativeCheckInputs = [ py.unittestCheckHook ];
          preCheck = ''
            cp -R ${old.cvxopt.src}/{tests,examples} .
          '';
          unittestFlags = [ "--start-directory=tests" ];
          pythonImportsCheck = map (name: "cvxopt.${name}") [
            "blas" "lapack" "amd" "cholmod" "umfpack" "glpk" "gsl" "fftw" "dsdp"
          ];
          meta = old.cvxopt.meta // { sourceProvenance = [ lib.sourceTypes.binaryNativeCode ]; };
        }
        else old.cvxopt;
    })
  ];
}
