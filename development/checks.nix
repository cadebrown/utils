{ pkgs, acceleration ? "cpu" }:
let
  profile = import ./. { inherit pkgs acceleration; };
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
assert (subset [ "rust" ]).files == { };
assert (subset [ "lean" "lean" ]).packages == (subset [ "lean" ]).packages;
assert (subset [ "native" ]).files ? ".config/setup/toolchains/llvm.cmake";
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
    for command in python uv ruff ty rustup rust-analyzer lake lean-pad node pnpm \
      tsc vite wrangler clangd lldb llvm-config mlir-opt go gopls zig zls java \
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
