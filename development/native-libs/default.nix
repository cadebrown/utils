# Only this command is linked into the workstation. Library discovery is scoped
# to its children, with no profile-wide include directories or compiler flags.
{
  pkgs,
  sdkInputs ? (import ../groups/expanded.nix { inherit pkgs; }).sdkInputs,
}:
let
  version = "1.0.0";
  inherit (pkgs) lib;
  inherit (pkgs.llvmPackages) clang openmp;
  # MoltenVK provides an ICD. The Vulkan loader and headers are separate.
  libraries = sdkInputs ++ [
    pkgs.vulkan-headers
    pkgs.vulkan-loader
  ];
  # FindPkgConfig also asks for private linker metadata. The pinned packages
  # do not propagate xcb's Xdmcp, GLib's profiling and regex, or Pango's
  # bidi and Thai dependencies to consumers as public build inputs.
  privateMetadata =
    with pkgs;
    [
      libxdmcp
      libsysprof-capture
      pcre2
      fribidi
      libthai
      libdatrie
    ]
    ++ lib.optionals pkgs.stdenv.hostPlatform.isLinux [
      # Linux GIO also lists mount and libselinux in Requires.private.
      util-linux
      libselinux
      libsepol
    ];
  dev = lib.closePropagation (map lib.getDev (libraries ++ privateMetadata));
  prefixes = lib.unique (map lib.getDev libraries ++ map lib.getLib libraries);
in
pkgs.writeShellApplication {
  name = "native-libs";
  passthru = { inherit version; };
  runtimeInputs = [
    clang
    pkgs.cmake
    pkgs.ninja
    pkgs.bash # Ninja starts build commands through sh.
    pkgs.pkg-config
    pkgs.glslang
    pkgs.shaderc
  ];
  runtimeEnv = {
    CC = "${clang}/bin/clang";
    CXX = "${clang}/bin/clang++";
    PKG_CONFIG = "${pkgs.pkg-config}/bin/pkg-config";
    PKG_CONFIG_PATH = lib.concatStringsSep ":" [
      (lib.makeSearchPathOutput "dev" "lib/pkgconfig" dev)
      (lib.makeSearchPathOutput "dev" "share/pkgconfig" dev)
    ];
    CMAKE_PREFIX_PATH = lib.concatStringsSep ":" prefixes;
    # Plain clang -fopenmp and FindOpenMP both need the split libomp.
    # Standalone wrappers lack stdenv's role flags for generic NIX_* variables.
    CPATH = "${lib.getDev openmp}/include";
    LIBRARY_PATH = "${lib.getLib openmp}/lib";
  }
  // lib.optionalAttrs pkgs.stdenv.hostPlatform.isDarwin {
    VK_DRIVER_FILES = "${pkgs.moltenvk}/share/vulkan/icd.d/MoltenVK_icd.json";
  };
  text = ''
    usage() {
      echo 'Usage: native-libs [--version | --check | -- COMMAND [ARG ...]]'
      echo 'With no arguments, open a clean Zsh for scientific and graphics builds.'
    }
    case "''${1:-}" in
      -h|--help) usage ;;
      --version) echo 'native-libs ${version}' ;;
      --check)
        if (( $# != 1 )); then usage >&2; exit 2; fi
        work=$(${pkgs.coreutils}/bin/mktemp -d)
        trap '${pkgs.coreutils}/bin/rm -rf -- "$work"' EXIT
        cmake -S ${./probe} -B "$work" -G Ninja
        cmake --build "$work" --parallel 1
        OMP_NUM_THREADS=2 "$work/native-probe"
        ;;
      --)
        shift
        if (( $# == 0 )); then usage >&2; exit 2; fi
        exec "$@"
        ;;
      "")
        if (( $# != 0 )) || [[ ! -t 0 ]]; then usage >&2; exit 2; fi
        exec ${pkgs.zsh}/bin/zsh -dfi
        ;;
      *) usage >&2; exit 2 ;;
    esac
  '';
  meta = {
    description = "Clang, OpenMP, graphics and scientific SDKs for a single command or shell";
    mainProgram = "native-libs";
    platforms = lib.platforms.darwin ++ lib.platforms.linux;
  };
}
