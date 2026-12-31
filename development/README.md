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

- **Python** provides [91 direct dependencies in eight groups](python/README.md) for scripting, notebooks, science, graphics and machine learning. The guide covers isolated checks, Jupyter kernel selection and the separate MLX interpreter. Use [uv](https://docs.astral.sh/uv/concepts/projects/sync/) for project environments, for example `uv sync --locked` and `uv run --locked pytest`. Use `ruff check`, `ruff format` and `ty check` at the project root. For editors use `ruff server` for linting and `ty server` for types.
- **Rust** uses the Nix-provided Rustup proxies and a [pinned compiler, components and targets](rust-toolchain.nix). Check `rustup show active-toolchain` in the project. Run `cargo nextest run` and `cargo test --doc` for library doctests. See the [Rust CLI and TUI](../templates/rust/README.md). The optional `rustExtras` group adds API, compatibility, mutation and cross-build tools.
- **Web** provides [Node 26 LTS](https://nodejs.org/en/about/previous-releases), pnpm, TypeScript, its language server, Biome, Vite and Wrangler. Use `pnpm install --frozen-lockfile`, then `pnpm exec vite` or `pnpm exec wrangler dev` for project versions. The standalone Vite package is `vitejs` in Nixpkgs. Add `webExtras` for Bun and Deno.
- **Native** selects one LLVM family for Clang, clangd, LLD, LLDB, LLVM and MLIR. Use a fresh build directory with `cmake -S . -B build-llvm -G Ninja --toolchain "$HOME/.config/setup/toolchains/llvm.cmake"`, then `cmake --build build-llvm`. This opts into compile commands and LLVM/MLIR CMake discovery per build. Samply records profiles. Linux adds GDB, perf, strace, heaptrack and mold. Kernel permissions determine which counters are available.
- **Go, Zig, Java and Lua** use groups `go`, `zig`, `java` and `lua` with gopls, ZLS, Eclipse JDT LS and lua-language-server. The Java group includes JDK 25, Maven and Gradle. Prefer a repository's own build wrapper.
- **Swift** relies on Apple's developer tools on macOS. Check `xcrun --find swift` and `xcrun --find sourcekit-lsp`. Linux exposes the Swift and SourceKit commands from a separate toolchain so its bundled Clang and LLDB stay private.
- **R and Julia** use groups `r` and `julia`. Start the R server with `R --vanilla --slave -e 'languageserver::run()'`. Point Julia editors at [julia-language-server](julia/README.md). Its Nix environment includes the server and matching dependencies. A clean account needs no package installation step.

## Native builds

The full workstation uses [one Nix LLVM selection](llvm.nix). `CC` and
`CXX` point to its Clang drivers. `LLVM_CONFIG`, `LLVM_DIR`, `MLIR_DIR`
and `LIBCLANG_PATH` point at the same release. Use `clang-format` and
`clang-tidy` from that profile and select `lldb` or `lldb-dap` for native
debugging. The LLVM CMake file also selects LLD, `llvm-ar`, `llvm-ranlib`
and `llvm-nm`. The NixOS linker wrapper retains runtime library paths.
For a custom profile, select the native and Rust groups and merge
`(import ./development/llvm.nix { inherit pkgs; }).packageSettings`.

On macOS, clangd uses the actual compiler in the compilation database to
discover SDK headers. Its [driver allowlist](https://clangd.llvm.org/guides/system-headers)
contains exact compiler paths from the selected Nix Clang and the Apple
command-line tools. A client that supplies its own `--query-driver` owns
the complete list. Keep writable checkout paths out of it. Standalone
`clang-tidy` honors `SDKROOT` or asks `xcrun` for the selected macOS SDK.
Choose checks in the project’s `.clang-tidy` or with `--checks`. On Linux
the Nixpkgs wrapper provides C++ headers even for loose source files.

The native Cargo target uses a Clang driver and LLD. On macOS install
Apple's developer tools for the SDK. The linker reads the SDK selected
by `xcrun --sdk macosx --show-sdk-path` to resolve system libraries such
as libiconv. Cross targets still need their own linker and SDK. To use
a project-specific Cargo linker instead, override the corresponding
`CARGO_TARGET_<TRIPLE>_LINKER` variable in that environment.

Keep project presets authoritative. For an independent build, the LLVM toolchain selects the locked Clang, LLVM and MLIR paths. On macOS use `apple.cmake` from the same directory when an Apple SDK compiler is required. Use a separate build directory for each toolchain. Both files enable [ccache launchers](https://cmake.org/cmake/help/latest/variable/CMAKE_LANG_COMPILER_LAUNCHER.html) for Ninja and Make. Pass `-DCMAKE_C_COMPILER_LAUNCHER= -DCMAKE_CXX_COMPILER_LAUNCHER=` to disable them in a fresh build, or set `options.development.cacheNativeBuilds = false`. Inspect local hits with `ccache -s`. These files leave other projects' compiler choices alone.

Run `bash development/test-llvm.sh` from the repository root to configure,
compile and run a C++20 project, link a real LLVM and MLIR client, open the
compilation database with clangd and check a loose file. The test also
exercises the Apple compiler route on macOS. You can pass an absolute
toolchain directory to test a staged profile with its own tools on PATH.
The [sample CMake target](test-llvm.sh) honors `LLVM_LINK_LLVM_DYLIB`.
Mixing a static LLVM component library and the shared LLVM library can
cause duplicate option registration at startup.

The [native group](native-libs/README.md) includes OpenMP, FFTW, GLFW, Cairo, Pango, Vulkan and OpenCL headers. Use `native-libs --check` to compile and run a scratch example. Prefix a command with `native-libs --` to put these libraries on its build paths, for example `native-libs -- pkg-config --modversion fftw3`. The application can choose its own runtime and graphics device.

## First Rust toolchain

The profile places its manifest in a dedicated directory outside your project tree. Review that file before running the networked install. Rustup may select the first installed toolchain as the default on an empty account.

```sh
(
  cd "$HOME/.config/setup/toolchains/rust" || exit 1
  cat rust-toolchain.toml
  rustup toolchain install --no-self-update
  rustup show active-toolchain
  rustup target list --installed
)
```

To choose the current preset as your account fallback, use `rustup default 1.101.0` after checking the manifest. [Project toolchain overrides](https://rust-lang.github.io/rustup/overrides.html) still take precedence. The default profile includes documentation, Clippy and rustfmt. The preset adds Rust sources, rust-analyzer, LLVM tools and target libraries for WebAssembly, Linux and Android. Cross-linking can also require a target SDK and linker. Set `options.development.rustToolchain` to override the exact channel, profile, components or targets. A Nix rollback restores the manifest. Select the prior Rustup default separately.

For compiler work the separate `rust-nightly` directory pins a dated nightly with Miri, LLVM tools, Rust sources and the Cranelift backend. Install it from that directory using the same Rustup command after installing stable. Use the exact channel from its manifest with `cargo +nightly-2026-12-31 miri test` in a trusted scratch project. The first run prepares a sysroot and may download dependencies. Leave stable as the default. Set `options.development.rustNightly = null` to omit this manifest.

## Lean experiments

The `lean` group keeps Elan's Lean and Lake proxies on PATH. Run
`lean-workstation status` to inspect the registered default without starting
a compiler. On a fresh account run `lean-workstation enroll` once, then
`lean --version` outside any project. This links the compiler already in the
Nix profile. A project’s `lean-toolchain` keeps precedence. To retain a
different default, use `lean-workstation link` and invoke `lean +workstation`
explicitly. See [registration and rollback](lean/README.md).

For a shared Mathlib scratch project, pick a published release [supported by
Mathlib](https://github.com/leanprover-community/mathlib4/blob/v4.37.1/lean-toolchain).
[lean-pad](lean-pad) initializes the project on request. This can download a
separately pinned compiler, dependencies and the
[Mathlib cache](https://leanprover-community.github.io/install/project.html).

```sh
lean-pad init leanprover/lean4:v4.37.1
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
