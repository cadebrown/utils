# Extra development commands for the workstation. Keep compilers, language
# runtimes and package-manager shims from replacing the profile's defaults.
{ pkgs, withGcc13 ? pkgs.stdenv.hostPlatform.isLinux, ... }:
let
  inherit (pkgs) lib;
  host = pkgs.stdenv.hostPlatform;
  llvm = pkgs.llvmPackages;
  # Alive2 21 needs LLVM 21's PassPlugin.h and OptimizationLevel::Os/Oz.
  # Keep its build on that API without changing the user's compiler or Clangd.
  alive = if pkgs.alive2.version == "21.0" then pkgs.alive2.override {
    llvm = pkgs.llvmPackages_21.llvm;
    clangStdenv = pkgs.llvmPackages_21.stdenv;
  } else pkgs.alive2;
  # This release uses C++20 headers without modules. On Apple silicon,
  # clang-scan-deps disagrees with the compiler about the PCH's stack
  # protector flags. Skip only module discovery and keep compiler hardening.
  slangServer = if host.system == "aarch64-darwin" && pkgs.slang-server.version == "0.3.1" then
    pkgs.slang-server.overrideAttrs (old: {
      cmakeFlags = old.cmakeFlags ++ [ (lib.cmakeBool "CMAKE_CXX_SCAN_FOR_MODULES" false) ];
    })
  else pkgs.slang-server;
  # trycmd guesses a target directory relative to OUT_DIR. Cargo now
  # nests that directory differently, and gives the test an exact path.
  console = pkgs.tokio-console.overrideAttrs (old: lib.optionalAttrs (old.version == "0.1.14") {
    postPatch = (old.postPatch or "") + ''
      substituteInPlace tokio-console/tests/cli-ui.rs \
        --replace-fail 'trycmd::cargo::cargo_bin("tokio-console")' \
          'std::path::PathBuf::from(env!("CARGO_BIN_EXE_tokio-console"))'
    '';
  });
  # Select in a project shell so switching profiles cannot alter SDK lookup.
  sdkInputs = with pkgs; [
    llvm.openmp opencl-headers glfw fftw cairo pango
  ] ++ lib.optional host.isDarwin pkgs.moltenvk;

  # Only link the requested entry points from packages with overlapping bin/
  # or support files. Keep the package reference for source and manual lookup.
  commands = name: package: aliases:
    let version = lib.getVersion package;
    in pkgs.runCommand "${name}-${version}" {
      inherit version;
      pname = name;
      passthru.workstationReference = package;
      passthru.exportedCommands = lib.attrNames aliases;
      meta = removeAttrs package.meta [ "mainProgram" "outputsToInstall" ];
    } ''
      mkdir -p "$out/bin"
      ${lib.concatStringsSep "\n" (lib.mapAttrsToList (dest: source: ''
        test -x ${lib.getBin package}/bin/${source}
        ln -s ${lib.getBin package}/bin/${source} "$out/bin/${dest}"
      '') aliases)}
    '';
  keep = names: lib.genAttrs names (name: name);
  binutils = pkgs.binutils-unwrapped.override { withAllTargets = true; };
  selected = [
    (commands "llvm-tablegen-extras" llvm.tblgen (keep [ "clang-tblgen" "mlir-tblgen" ]))
    (commands "clang-extra-commands" llvm.clang-unwrapped (keep [ "diagtool" "pp-trace" ]))
    (commands "llvm-lit" pkgs.lit { lit = "lit"; llvm-lit = "lit"; })
    (commands "gnu-binary-tools" binutils {
      gaddr2line = "addr2line";
      gnm = "nm";
      gobjcopy = "objcopy";
      gobjdump = "objdump";
      greadelf = "readelf";
      gsize = "size";
      gstrings = "strings";
      gstrip = "strip";
    })
    (commands "gnu-make" pkgs.gnumake { gmake = "make"; })
    (commands "measureme-tools" pkgs.measureme (keep [ "summarize" "crox" "mmview" "stack_collapse" ]))
    (commands "corepack" pkgs.corepack { corepack = "corepack"; })
    (commands "luajit" pkgs.luajit { luajit = "luajit"; })
    (commands "conan" (import ./conan.nix { inherit pkgs; }) { conan = "conan"; })
    (commands "slang-server" slangServer { slang-server = "slang-server"; })
    (commands "slang-format" pkgs.slang-format { slang-format = "slang-format"; })
  ] ++ lib.optional withGcc13 (commands "gcc13-tools" pkgs.gcc13 {
    gcc-13 = "gcc";
    "g++-13" = "g++";
  });
  common = with pkgs; [
    # Native builds, compiler regression reduction and profiling.
    bazel-watcher cc65 gersemi gcovr csmith creduce alive
    bloaty pprof inferno perfetto.tools
    # HDL and graphics compilers.
    (lib.getBin glslang) (lib.getBin shaderc)
    (lib.getBin spirv-tools) spirv-cross spirv-llvm-translator
    # Rust libraries, release tools, interop and WebAssembly.
    cargo-minimal-versions cargo-msrv cargo-sort cargo-generate cargo-llvm-lines
    cargo-modules cargo-binutils cargo-pgo cargo-bisect-rustc cargo-careful
    cargo-cache cargo-clean-all cargo-shear git-cliff rust-script critcmp
    rust-bindgen rust-cbindgen rustup-toolchain-install-master console
    maturin wasmtime wabt
    # Other toolchains, language servers, test runners and JS/TS tooling.
    gotestsum dotnet-sdk_11 opam ocaml ocamlPackages.ocaml-lsp
    lefthook typos-lsp yamllint rubocop vale
    miniserve oxlint tsgolint vscode-js-debug
  ];
  linux = with pkgs; [
    llvm.bolt ltrace uftrace bpftrace hotspot cvise elfutils pahole patchelf
    pax-utils vulkan-tools
  ];
in
{
  description = "Additional compiler, profiling, HDL, Rust, Go, WebAssembly, JavaScript and language tools.";
  workflow = "Choose the project's compiler and package manager first. Use clang-tblgen and mlir-tblgen for generated code, pp-trace for preprocessing, greadelf for ELF inspection and trace_processor_shell for Perfetto traces. Check SystemVerilog with slang-server or slang-format. Use gotestsum for Go tests and oxlint with tsgolint for TypeScript. Corepack, LuaJIT and alternate GCC commands leave the primary runtimes in place. Start miniserve only on request and choose its serving root explicitly.";
  # Bazelisk downloads a Bazel binary that does not work on stock NixOS.
  packages = selected ++ common ++ lib.optionals host.isLinux linux
    ++ lib.optional host.isDarwin pkgs.bazelisk;
  inherit sdkInputs;
  external = [
    "Rustup llvm-tools for cargo-binutils and nightly Rust for selected compiler experiments"
    "The native group provides native-libs for OpenMP, OpenCL headers, GLFW, FFTW, Cairo and Pango. Project shells can select sdkInputs directly. Apple silicon also offers MoltenVK."
    "The pinned package set retired cargo-sweep. Use cargo-clean-all only for an explicitly requested cleanup."
    "Board access, alternate debug clients and project-specific testing tools such as cargo-fuzz require separate setup."
  ] ++ lib.optional (!withGcc13) "Enable withGcc13 for legacy gcc-13 and g++-13 projects."
    ++ lib.optional host.isDarwin "Use the Apple developer tools for SDK builds. Monitoring extras provide macprof for local sampling."
    ++ lib.optional host.isLinux "Use the Nix Bazel package. Bazelisk's downloaded binaries are unsupported on stock NixOS."
    ++ lib.optional (!host.isLinux) "Linux only: BOLT, ltrace, uftrace, bpftrace, Hotspot, C-Vise, elfutils, pahole, patchelf, pax-utils and Vulkan tools.";
}
