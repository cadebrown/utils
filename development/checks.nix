{ pkgs, acceleration ? "cpu" }:
let
  profile = import ./. { inherit pkgs acceleration; };
  native = import ./llvm.nix { inherit pkgs; };
  cmake = profile.files.".config/setup/toolchains/llvm.cmake";
  subset = enable: import ./. { inherit pkgs enable; };
  fails = attrs: !(builtins.tryEval (import ./. ({ inherit pkgs; } // attrs))).success;
  binaries = pkgs.buildEnv {
    name = "development-binaries";
    paths = profile.packages;
    pathsToLink = [ "/bin" ];
    ignoreCollisions = false;
  };
in
assert fails { acceleration = "guess"; };
assert fails { acceleration = if pkgs.stdenv.hostPlatform.isLinux then "metal" else "cuda"; };
assert fails { enable = [ "typo" ]; };
assert (subset [ ]).packages == [ ];
assert (subset [ "rust" ]).files ? ".config/setup/toolchains/rust/rust-toolchain.toml";
assert !((subset [ "lean" ]).files ? ".config/setup/toolchains/rust/rust-toolchain.toml");
assert builtins.elem "miri" (builtins.fromTOML
  (subset [ "rust" ]).files.".config/setup/toolchains/rust-nightly/rust-toolchain.toml").toolchain.components;
assert !((import ./. { inherit pkgs; enable = [ "rust" ]; rustNightly = null; }).files
  ? ".config/setup/toolchains/rust-nightly/rust-toolchain.toml");
assert (subset [ "lean" "lean" ]).packages == (subset [ "lean" ]).packages;
assert (subset [ "native" ]).files ? ".config/setup/toolchains/llvm.cmake";
assert ((subset [ "native" ]).files ? ".config/setup/toolchains/apple.cmake") == pkgs.stdenv.hostPlatform.isDarwin;
assert builtins.elem native.clangTools profile.groups.native;
assert pkgs.lib.getName native.clangTools == "clang-tools";
assert builtins.all (driver: pkgs.lib.hasPrefix "/" driver && !(pkgs.lib.hasInfix "*" driver))
  native.drivers;
assert builtins.all (p: pkgs.lib.hasInfix (builtins.unsafeDiscardStringContext p) cmake)
  (with native.paths; [ CC CXX linker LLVM_DIR MLIR_DIR ]);
assert pkgs.stdenv.hostPlatform.isDarwin || native.clangTools == native.llvm.clang-tools;
{
  # For evaluation-only CI, force complete derivations without building them.
  manifest = map (p: p.drvPath) (
    profile.packages ++ profile.groups.webExtras ++ profile.groups.rustExtras
    ++ pkgs.lib.optional (profile ? cudaShell) profile.cudaShell
  );
  # The real build also catches command collisions and broken imports.
  smoke = pkgs.runCommand "check-development" { } ''
    export HOME="$TMPDIR/home"
    mkdir "$HOME"
    cd "$HOME"
    export PATH=${binaries}/bin:"$PATH"
    for command in python uv ruff ty rustup rust-analyzer lake lean-pad lean-workstation node pnpm \
      tsc vite wrangler clang clang++ clangd clang-format clang-tidy lldb lldb-dap llvm-config mlir-opt native-libs go gopls zig zls java \
      julia julia-language-server Rscript lua lua-language-server \
      ${pkgs.lib.optionalString pkgs.stdenv.hostPlatform.isLinux "swift swift-build sourcekit-lsp"} \
      ${pkgs.lib.optionalString (acceleration == "cuda") "nvcc cuda-gdb"}; do
      test -x "${binaries}/bin/$command"
    done
    python -I -c 'import jax, numpy, pandas, polars, scipy, sklearn, sympy, torch, yaml'
    Rscript --vanilla -e 'stopifnot(requireNamespace("languageserver", quietly=TRUE))'
    node -e 'if (!process.release.lts) process.exit(1)'
    printf 'module {}\n' | mlir-opt >/dev/null
    ${pkgs.lib.optionalString (acceleration == "cpu") "check-torch-device"}
    touch "$out"
  '';
}
