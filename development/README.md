# Development tools

Use the full set on a workstation or choose groups when disk space, build time or a project toolchain matters. Julia, R, LLVM and PyTorch make the full closure large. The module only describes packages and files. Nothing runs at login.

```nix
# As part of mkProfile
{
  acceleration = "cpu";
  options.development.enable = [ "python" "rust" "lean" "native" "web" ];
}
```

Direct use works with `import ./development { inherit pkgs; enable = [ "web" ]; }`. The result provides `packages`, home-relative `files`, named package `groups` and an `external` list of prerequisites. An empty list disables every group. Unknown groups and unsupported accelerator targets fail evaluation. Remove groups and rebuild the consumer profile to roll back. Project files, language-manager downloads and scratch projects remain yours.

## First use

- **Python** provides one interactive Python with IPython, JupyterLab, NumPy, SciPy, SymPy, pandas, Polars, Arrow, plotting, scikit-learn, JAX, PyTorch and the libraries in [python.nix](python.nix). Use [uv](https://docs.astral.sh/uv/concepts/projects/sync/) for project environments, for example `uv sync --locked` and `uv run --locked pytest`. Use `ruff check`, `ruff format` and `ty check` at the project root. For editors use `ruff server` for linting and `ty server` for types.
- **Rust** uses rustup proxies so each checkout can select its own compiler. On a fresh installation run `rustup toolchain install stable --profile minimal --component rust-analyzer,rust-src,rustfmt,clippy,llvm-tools-preview` and choose `rustup default stable` if needed. In a pinned project check `rustup show active-toolchain` and add any missing components to that toolchain. Run `cargo nextest run` and `cargo test --doc` for library doctests. See the [working Rust CLI and TUI](../templates/rust/README.md). The optional `rustExtras` group adds API, compatibility, mutation and cross-build tools.
- **Web** provides [Node 26 LTS](https://nodejs.org/en/about/previous-releases), pnpm, TypeScript, its language server, Biome, Vite and Wrangler. Use `pnpm install --frozen-lockfile`, then `pnpm exec vite` or `pnpm exec wrangler dev` for project versions. The standalone Vite package is `vitejs` in Nixpkgs. Add `webExtras` for Bun and Deno.
- **Native** selects one LLVM family for Clang, clangd, LLD, LLDB, LLVM and MLIR. Use a fresh build directory with `cmake -S . -B build-llvm -G Ninja --toolchain "$HOME/.config/setup/toolchains/llvm.cmake"`, then `cmake --build build-llvm`. This opts into compile commands and LLVM/MLIR CMake discovery per build. Samply records profiles. Linux adds GDB, perf, strace, heaptrack and mold. Kernel permissions determine which counters are available.
- **Go, Zig, Java and Lua** use groups `go`, `zig`, `java` and `lua` with gopls, ZLS, Eclipse JDT LS and lua-language-server. The Java group includes JDK 25, Maven and Gradle. Prefer a repository's own build wrapper.
- **Swift** relies on Apple's developer tools on macOS. Check `xcrun --find swift` and `xcrun --find sourcekit-lsp`. Linux exposes the Swift and SourceKit commands from a separate toolchain so its bundled Clang and LLDB stay private.
- **R and Julia** use groups `r` and `julia`. Start the R server with `R --vanilla --slave -e 'languageserver::run()'`. Once, install [LanguageServer.jl](https://github.com/julia-vscode/LanguageServer.jl#installation-and-usage) with `julia --startup-file=no --project=@language-server -e 'using Pkg; Pkg.add("LanguageServer")'`. Point your editor at `julia-language-server`. Its dependencies live separately from the project.

## Lean experiments

The `lean` group installs Elan's Lean and Lake proxies and [lean-pad](lean-pad), also runnable directly with Elan and Git on PATH. For a shared scratch project, pick a published Lean release supported by Mathlib. Initialization downloads the project and [Mathlib cache](https://leanprover-community.github.io/install/project.html).

```sh
lean-pad init leanprover/lean4:v4.30.0
printf 'import Mathlib\n#check Nat.Prime\n' | lean-pad --scratch
printf '#check Nat.succ\n' | lean-pad
```

The default command checks stdin in the nearest enclosing Lake project or standalone toolchain directory and uses scratch only when neither exists. It never upgrades a checkout. As with any Lake invocation, run it in a trusted project. Scratch defaults to `$XDG_DATA_HOME/lean-pad` or `~/.local/share/lean-pad`. Set an absolute `LEAN_PAD_DIR` to isolate another version. Initialization refuses an existing directory. If cache fetching fails after creation, inspect the project and rerun `lake exe cache get` there.

## Hardware selection

`check-torch-device` runs a small tensor calculation on the requested device and fails if unavailable. The default `cpu` checks the CPU. On Apple silicon `metal` uses the [MPS backend](https://docs.pytorch.org/docs/stable/notes/mps.html) already enabled in the Darwin build. On Linux `cuda` requests CUDA-enabled PyTorch and adds NVCC, the CUDA runtime and CUDA-GDB to `native`. Set the consumer's Nixpkgs license policy explicitly and supply a compatible NVIDIA driver. CUDA can trigger substantial local builds. For a CUDA project use the module's `cudaShell` to get a compatible host compiler, headers, runtime and cuBLAS together. This selection leaves JAX on its standard build and lets each program choose its own device.

## Checks

Run `./development/test-lean-pad.sh` without network access. Import [checks.nix](checks.nix) with the same `pkgs` and `acceleration` to evaluate `manifest` and build `smoke`. The latter checks executable collisions, scientific imports and basic CLI behavior. GPU checks belong on the target hardware outside the build sandbox.

## Apple silicon compiler cache

[ccache issue 1834](https://github.com/ccache/ccache/issues/1834) affects exact dependency-file checks with Clang 23. The ccache 4.14.4 package builds and tests with Clang 22 on this platform. The selected Clang, clangd, LLDB and MLIR stay on the profile’s LLVM version. When updating, retest the package without the override. Also run a cache miss and hit with the current Clang and `-MMD`, compare object and dependency files against a direct compile, then edit an included header and confirm a new miss.

## Profile groups and documentation

Select combinations of `math`, `proofs`, `research`, `publishing`, `localML`, `quality`, `releaseTools`, `buildTools`, `hdl`, `creative`, `compilerExtras`, `languageExtras` and `serviceTools` using `options.development.enable`. Existing language groups remain independent. [The environment guide](../docs/environment.md) describes package documentation and generated skills. The [service guide](groups/services/README.md) covers Rust references, paper discovery, optional integrations and local application control.

The `quality` group supplies both Playwright Test and [Microsoft’s agent CLI](https://github.com/microsoft/playwright-cli). Run `playwright-cli --help` in the active environment. The CLI uses its declared runtime. It never replaces a project's own Playwright lockfile.

On Apple silicon the optional `overlays.workstation-darwin` overlay replaces GEOS 3.14.1 with [3.14.2](https://libgeos.org/usage/download/) and uses strict floating-point semantics for its exception tests. The same overlay links libftdi 1.6rc1 to the Python 3 library found by CMake and builds Microsoft GSL 4.2.2 with Clang 22 to run its tests under its strict warning policy. For CPython 3.14 it also selects the [macOS 15+ CVXOPT 1.3.3 arm64 wheel](https://pypi.org/project/cvxopt/1.3.3/#files) with its matching SuiteSparse libraries. The original source tests and separate extension imports run on that wheel. These fixes are conditional on the affected versions. Check each one again when advancing nixpkgs.
