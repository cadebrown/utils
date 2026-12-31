# One compiler family for the native profile, its editors and CMake projects.
{ pkgs }:
let
  inherit (pkgs) lib;
  llvm = pkgs.llvmPackages;
  host = pkgs.stdenv.hostPlatform;
  # LLVM's imported CMake targets refer to these packages. Include the
  # separate Nix headers and libraries so CMake never adds a whole Apple
  # SDK usr/include directory ahead of libc++ merely to find zlib.
  dependencies = with pkgs; [ zlib libffi libedit libxml2 zstd ];
  prefixes = lib.unique (map lib.getDev dependencies ++ map lib.getLib dependencies);
  paths = {
    CC = "${llvm.clang}/bin/clang";
    CXX = "${llvm.clang}/bin/clang++";
    LLVM_CONFIG = "${llvm.llvm.dev}/bin/llvm-config";
    LLVM_DIR = "${llvm.llvm.dev}/lib/cmake/llvm";
    MLIR_DIR = "${llvm.mlir.dev}/lib/cmake/mlir";
    LIBCLANG_PATH = "${llvm.libclang.lib}/lib";
    # Direct ld.lld on NixOS loses libstdc++ and libgcc runtime paths.
    linker = if host.isDarwin then "${llvm.lld}/bin/ld64.lld" else "${llvm.bintools}/bin/ld";
  };

  # The Darwin wrapper mixes libc++ with the active SDK unless clangd queries
  # the real CDB compiler. Permit exact trusted paths only. Linux's existing
  # Nix wrapper supplies libstdc++ headers for files without a build directory.
  drivers = lib.concatMap (base: map (exe: "${base}/${exe}") [
    "clang" "clang++" "cc" "c++"
  ]) ([ "${llvm.clang}/bin" ] ++ lib.optional host.isDarwin "/usr/bin");
  original = llvm.clang-tools;
  clangd = pkgs.writeShellScript "workstation-clangd" ''
    # An explicit client or project choice owns the complete allowlist.
    # Disable globbing while scanning CLANGD_FLAGS for an explicit flag.
    set -f
    for flag in "$@" ''${CLANGD_FLAGS:-}; do
      case "$flag" in
        --query-driver|--query-driver=*|-query-driver|-query-driver=*)
          exec ${original}/bin/clangd "$@" ;;
      esac
    done
    exec ${original}/bin/clangd ${lib.escapeShellArg "--query-driver=${lib.concatStringsSep "," drivers}"} "$@"
  '';
  # clang-tidy has no --query-driver. Keep the selected SDK's C and C++
  # headers together by using the same Nix binary without extra include flags.
  clangTidy = pkgs.writeShellScript "workstation-clang-tidy" ''
    if [[ -z ''${SDKROOT:-} ]]; then
      SDKROOT=$(/usr/bin/xcrun --sdk macosx --show-sdk-path 2>/dev/null) \
        || exec ${original}/bin/clang-tidy "$@"
      export SDKROOT
    fi
    exec ${original}/bin/clang-tidy-unwrapped "$@"
  '';
  clangTools = if !host.isDarwin then original else pkgs.symlinkJoin {
    inherit (original) name version meta;
    paths = [ original ];
    passthru.workstationReference = original;
    postBuild = ''
      test -L "$out/bin/clangd"
      test -x "$out/bin/clang-tidy-unwrapped"
      ln -sfn ${clangd} "$out/bin/clangd"
      ln -sfn ${clangTidy} "$out/bin/clang-tidy"
    '';
  };
  # Cargo passes its linker the SDK sysroot, but Nix Clang's own search
  # paths omit Apple's libiconv. Use the selected developer SDK for stubs
  # so the resulting executable links the system library by install name.
  cargoLinker = pkgs.writeShellScript "workstation-cargo-linker" ''
    set -eu
    ${lib.optionalString host.isDarwin ''
      sdk=$(/usr/bin/xcrun --sdk macosx --show-sdk-path)
      test -d "$sdk/usr/lib"
      set -- "$@" "-L$sdk/usr/lib"
    ''}
    exec ${paths.CC} --ld-path=${paths.linker} "$@"
  '';
  cargoKey = "CARGO_TARGET_${lib.toUpper (builtins.replaceStrings [ "-" ] [ "_" ] host.rust.rustcTarget)}_LINKER";
in {
  inherit clangTools drivers llvm paths cargoLinker;
  packageSettings = {
    clang-wrapper.environment = { inherit (paths) CC CXX; };
    clang-tools.environment = { inherit (paths) LIBCLANG_PATH; };
    llvm.environment = { inherit (paths) LLVM_CONFIG LLVM_DIR; };
    mlir.environment = { inherit (paths) MLIR_DIR; };
    rustup.environment.${cargoKey} = toString cargoLinker;
  };
  toolchain = ''
    set(CMAKE_C_COMPILER "${paths.CC}" CACHE FILEPATH "Nix Clang")
    set(CMAKE_CXX_COMPILER "${paths.CXX}" CACHE FILEPATH "Nix Clang++")
    set(CMAKE_AR "${llvm.llvm}/bin/llvm-ar" CACHE FILEPATH "LLVM archiver")
    set(CMAKE_RANLIB "${llvm.llvm}/bin/llvm-ranlib" CACHE FILEPATH "LLVM archive index")
    set(CMAKE_NM "${llvm.llvm}/bin/llvm-nm" CACHE FILEPATH "LLVM symbols")
    foreach(kind EXE SHARED MODULE)
      set(CMAKE_''${kind}_LINKER_FLAGS_INIT "--ld-path=${paths.linker}")
    endforeach()
    set(LLVM_DIR "${paths.LLVM_DIR}" CACHE PATH "LLVM package")
    set(MLIR_DIR "${paths.MLIR_DIR}" CACHE PATH "MLIR package")
    list(APPEND CMAKE_PREFIX_PATH ${lib.concatMapStringsSep " " (p: ''"${p}"'') prefixes})
    list(REMOVE_DUPLICATES CMAKE_PREFIX_PATH)
  '';
}
