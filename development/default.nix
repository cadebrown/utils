{
  pkgs,
  acceleration ? "cpu",
  enable ? [
    "python"
    "rust"
    "lean"
    "web"
    "native"
    "go"
    "zig"
    "swift"
    "java"
    "julia"
    "r"
    "lua"
  ],
  ...
}:
let
  inherit (pkgs) lib;
  host = pkgs.stdenv.hostPlatform;
  llvm = pkgs.llvmPackages;
  selected = name: builtins.elem name enable;
  cuda = acceleration == "cuda";
  pythonEnv = import ./python.nix { inherit pkgs acceleration; };
  python = pythonEnv.package;
  device = if acceleration == "metal" then "mps" else acceleration;
  probe = pkgs.writeText "check-torch-device.py" ''
    import torch
    x = torch.arange(5, dtype=torch.float32, device="${device}")
    if (x @ x).item() != 30:
        raise RuntimeError("incorrect dot product")
    print(x.device, torch.__version__)
  '';

  # The Swift toolchain must keep its own adjacent Clang and LLDB for internal
  # use. Export only Swift entry points to avoid changing the C++ toolchain.
  swiftTools = pkgs.runCommand "swift-tools-${pkgs.swift.version}" { } ''
    mkdir -p "$out/bin"
    for tool in ${pkgs.swiftPackages.swift-toolchain}/bin/swift* \
                ${pkgs.swiftPackages.swift-toolchain}/bin/sourcekit-lsp \
                ${pkgs.swiftpm}/bin/swift-*; do
      test -x "$tool"
      ln -s "$tool" "$out/bin/"
    done
  '';

  groups = {
    python = [
      python pkgs.uv pkgs.ruff pkgs.ty
      (pkgs.writeShellScriptBin "check-torch-device" ''
        exec ${python}/bin/python -I ${probe}
      '')
    ];
    rust = with pkgs; [
      # rustup owns rustc, cargo, rustfmt, clippy and rust-analyzer proxies.
      rustup cargo-binstall cargo-nextest cargo-expand cargo-insta
      cargo-deny cargo-llvm-cov cargo-hack cargo-bloat cargo-flamegraph
      bacon sccache
    ];
    lean = [
      pkgs.elan
      (pkgs.writeShellScriptBin "lean-pad" ''
        export PATH=${lib.makeBinPath [ pkgs.elan pkgs.git pkgs.coreutils ]}:"$PATH"
        ${builtins.readFile ./lean-pad}
      '')
    ];
    web = with pkgs; [
      nodejs_26 pnpm typescript typescript-language-server
      vitejs wrangler biome
    ];
    native = with pkgs; [
      cmake ninja meson pkg-config ccache neocmakelsp cppcheck asm-lsp
      # llvm-config is split out of the main LLVM tools output.
      llvm.clang llvm.clang-tools llvm.llvm llvm.llvm.dev llvm.lld llvm.lldb llvm.mlir
      samply
    ] ++ lib.optionals host.isLinux [
      gdb perf strace heaptrack mold
    ] ++ lib.optionals cuda [
      cudaPackages.cuda_nvcc cudaPackages.cuda_cudart cudaPackages.cuda_gdb
    ];
    go = with pkgs; [ go gopls delve gofumpt golangci-lint ];
    zig = [ pkgs.zig pkgs.zls ];
    swift = lib.optional (!host.isDarwin) swiftTools;
    java = with pkgs; [
      jdk25 jdt-language-server maven gradle_9
      # Upstream hashes only the final directory name. Give distinct projects
      # named, for example, "src" independent Eclipse workspaces.
      (writeShellScriptBin "jdtls-project" ''
        set -euo pipefail
        key=$(pwd -P | ${coreutils}/bin/sha256sum)
        cache="''${XDG_CACHE_HOME:-$HOME/.cache}/jdtls/''${key%% *}"
        ${coreutils}/bin/mkdir -p "$cache"
        exec ${jdt-language-server}/bin/jdtls -data "$cache" "$@"
      '')
    ];
    julia = [
      pkgs.julia-bin
      (pkgs.writeShellScriptBin "julia-language-server" ''
        exec ${pkgs.julia-bin}/bin/julia --startup-file=no --project=@language-server \
          -e 'using LanguageServer; runserver()' "$@"
      '')
    ];
    r = [
      (pkgs.rWrapper.override {
        packages = with pkgs.rPackages; [ languageserver data_table ggplot2 dplyr ];
      })
    ];
    lua = with pkgs; [ lua lua-language-server stylua ];
    # Optional configuration languages, runtimes and Rust release tooling.
    languageTools = with pkgs; [
      nixd bash-language-server yaml-language-server taplo starpls protols terraform-ls
    ];
    ruby = [ pkgs.ruby pkgs.ruby-lsp ];
    systemverilog = [ pkgs.svls ];
    webExtras = with pkgs; [ deno bun ];
    rustExtras = with pkgs; [ cargo-semver-checks cargo-public-api cargo-mutants cargo-zigbuild ];
  };

  files = lib.optionalAttrs (selected "native") {
    ".config/setup/toolchains/llvm.cmake" = ''
      set(CMAKE_C_COMPILER "${llvm.clang}/bin/clang")
      set(CMAKE_CXX_COMPILER "${llvm.clang}/bin/clang++")
      set(CMAKE_EXPORT_COMPILE_COMMANDS ON CACHE BOOL "Write compile_commands.json")
      set(LLVM_DIR "${llvm.llvm.dev}/lib/cmake/llvm" CACHE PATH "LLVM package")
      set(MLIR_DIR "${llvm.mlir.dev}/lib/cmake/mlir" CACHE PATH "MLIR package")
    '';
  };
in
assert lib.assertMsg (builtins.elem acceleration [ "cpu" "metal" "cuda" ])
  "development.acceleration must be cpu, metal or cuda";
assert lib.assertMsg (acceleration != "metal" || host.system == "aarch64-darwin")
  "Metal requires Apple silicon on Darwin";
assert lib.assertMsg (!cuda || builtins.elem host.system [ "x86_64-linux" "aarch64-linux" ])
  "CUDA requires a supported Linux host and an explicit license policy";
assert lib.assertMsg (lib.all (name: builtins.hasAttr name groups) enable)
  "Unknown development group. Choose from ${lib.concatStringsSep ", " (builtins.attrNames groups)}";
{
  inherit groups files enable;
  pythonLibraries = if selected "python" then pythonEnv.names else [];
  packages = lib.concatMap (name: groups.${name}) (lib.unique enable);
  external = lib.optional (selected "swift" && host.isDarwin) "Apple developer tools (Swift, SourceKit-LSP)"
    ++ lib.optional (selected "rust") "rustup toolchain and rust-analyzer component"
    ++ lib.optional (selected "lean") "Elan toolchain and project-local Mathlib cache"
    ++ lib.optional (selected "julia") "LanguageServer.jl in a dedicated Julia environment"
    ++ lib.optional (selected "languageTools") "Bazel and Terraform for project-specific language features"
    ++ lib.optional cuda "NVIDIA driver compatible with the selected CUDA runtime";
} // lib.optionalAttrs (cuda && selected "native") {
  cudaShell = (pkgs.mkShell.override { stdenv = pkgs.cudaPackages.backendStdenv; }) {
    nativeBuildInputs = [ pkgs.cmake pkgs.ninja pkgs.cudaPackages.cuda_nvcc ];
    buildInputs = with pkgs.cudaPackages; [ cccl cuda_cudart libcublas ];
  };
}
