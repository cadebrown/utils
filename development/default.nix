{
  pkgs,
  acceleration ? "cpu",
  fullDocs ? true,
  mlxMacOSMajor ? 15,
  rustToolchain ? {},
  rustNightly ? {
    channel = "nightly-2026-12-31";
    profile = "minimal";
    targets = [];
    components = [ "rust-src" "miri" "llvm-tools-preview" "rustc-codegen-cranelift-preview" ];
  },
  cacheNativeBuilds ? true,
  excludedServers ? [],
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
    "portable"
    "expanded"
  ],
  ...
}:
let
  inherit (pkgs) lib;
  host = pkgs.stdenv.hostPlatform;
  nativeTools = import ./llvm.nix { inherit pkgs; };
  inherit (nativeTools) llvm;
  # ccache/ccache#1834: Clang 23 adds SDKSettings.json to macOS dependency
  # files. Keep the exact upstream assertions and scope Clang 22 to this build.
  compilerCache = if host.system == "aarch64-darwin" && pkgs.ccache.version == "4.14.4"
    then pkgs.ccache.override { stdenv = pkgs.llvmPackages_22.stdenv; }
    else pkgs.ccache;
  # These settings apply only when a project opts into one of the profiles.
  # A pre-existing cache entry or a -D argument always wins.
  nativeDefaults = ''
    set(CMAKE_EXPORT_COMPILE_COMMANDS ON CACHE BOOL "Write compile_commands.json")
  '' + lib.optionalString cacheNativeBuilds ''
    set(CMAKE_C_COMPILER_LAUNCHER "${compilerCache}/bin/ccache" CACHE STRING "Cache C compilation")
    set(CMAKE_CXX_COMPILER_LAUNCHER "${compilerCache}/bin/ccache" CACHE STRING "Cache C++ compilation")
  '';
  selected = name: builtins.elem name enable;
  cuda = acceleration == "cuda";
  pythonEnv = import ./python.nix {
    inherit pkgs acceleration;
    standaloneHubCli = selected "localML";
  };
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

  additions = import ./groups { inherit pkgs acceleration fullDocs mlxMacOSMajor; };
  baseGuides = import ../nix/guidebook.nix;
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
      (import ./lean { inherit pkgs; })
      (pkgs.writeShellScriptBin "lean-pad" ''
        export PATH=${lib.makeBinPath [ pkgs.elan pkgs.git pkgs.coreutils ]}:"$PATH"
        ${builtins.readFile ./lean-pad}
      '')
    ];
    web = with pkgs; [
      (nodejs_26 // { workstationReference = nodejs-slim_26; })
      pnpm typescript typescript-language-server
      vitejs wrangler biome
      (pkgs.runCommand "workerd-from-wrangler" {
        meta = {
          mainProgram = "workerd";
          description = "The exact local Workers runtime shipped with Wrangler";
          homepage = "https://github.com/cloudflare/workerd";
        };
      } ''
        runtime=${pkgs.wrangler}/lib/node_modules/workerd/bin/workerd
        test -x "$runtime"
        mkdir -p "$out/bin"
        ln -s "$runtime" "$out/bin/workerd"
      '')
    ];
    native = with pkgs; [
      cmake ninja meson pkg-config compilerCache neocmakelsp cppcheck asm-lsp
      (import ./native-libs { inherit pkgs; inherit (additions.expanded) sdkInputs; })
      # llvm-config is split out of the main LLVM tools output.
      llvm.clang nativeTools.clangTools llvm.llvm llvm.llvm.dev llvm.lld llvm.lldb llvm.mlir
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
    julia = [ pkgs.julia-bin (import ./julia { inherit pkgs; }) ];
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
  } // lib.mapAttrs (_: group: group.packages) additions;

  guides = lib.genAttrs enable (name:
    (additions.${name} or baseGuides.${name}) // {
      packages = groups.${name};
      external = (additions.${name}.external or [])
        ++ lib.optional (name == "swift" && host.isDarwin) "Apple developer tools (Swift, SourceKit-LSP)"
        ++ lib.optional (name == "rust") "Install the pinned toolchain from ~/.config/setup/toolchains/rust with Rustup on demand."
        ++ lib.optional (name == "lean") "Run lean-workstation enroll once on a fresh account. Project pins and the Mathlib cache stay separate."
        ++ lib.optional (name == "languageTools") "Terraform or OpenTofu for project-specific features"
        ++ lib.optional (name == "native" && cuda) "NVIDIA driver compatible with the selected CUDA runtime";
    });
  files = lib.optionalAttrs (selected "rust") {
    ".config/setup/toolchains/rust/rust-toolchain.toml" =
      import ./rust-toolchain.nix (rustToolchain // { system = host.system; });
  } // lib.optionalAttrs (selected "rust" && rustNightly != null) {
    ".config/setup/toolchains/rust-nightly/rust-toolchain.toml" =
      import ./rust-toolchain.nix (rustNightly // { system = host.system; });
  } // lib.optionalAttrs (selected "native") {
    ".config/setup/toolchains/llvm.cmake" = nativeTools.toolchain + nativeDefaults;
  } // lib.optionalAttrs (selected "native" && host.isDarwin) {
    ".config/setup/toolchains/apple.cmake" = ''
      set(CMAKE_C_COMPILER "/usr/bin/clang")
      set(CMAKE_CXX_COMPILER "/usr/bin/clang++")
      ${nativeDefaults}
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
  inherit guides;
  servers = if selected "serviceTools" then removeAttrs additions.serviceTools.servers excludedServers else {};

  pythonLibraries = if selected "python" then pythonEnv.names else [];
  packages = lib.concatMap (name: groups.${name}) (lib.unique enable);
  external = lib.unique (lib.concatMap (name: guides.${name}.external) enable);
} // lib.optionalAttrs (cuda && selected "native") {
  cudaShell = (pkgs.mkShell.override { stdenv = pkgs.cudaPackages.backendStdenv; }) {
    nativeBuildInputs = [ pkgs.cmake pkgs.ninja pkgs.cudaPackages.cuda_nvcc ];
    buildInputs = with pkgs.cudaPackages; [ cccl cuda_cudart libcublas ];
  };
}
