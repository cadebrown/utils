# Expanded development tools

Select the `expanded` development group for build analysis, profiling, hardware design,
additional language tooling, and JavaScript and WebAssembly projects. The locked
Nixpkgs input supplies the versions. Review its changes before updating a host.

## Command choices

| Task | Commands and behavior |
| --- | --- |
| Build and debug | `ibazel`, `conan`, `cc65`, `gmake`, `gcovr`, `gersemi`, `bloaty`. Bazelisk is available on macOS. Use the Nix Bazel on NixOS because the pinned Bazelisk package warns that its downloads are incompatible. |
| LLVM | The selected LLVM family supplies `clang-tblgen`, `mlir-tblgen`, `diagtool`, and `pp-trace`. `llvm-lit` links to the packaged `lit` command, which has its own release cycle. |
| Object files and traces | GNU binutils use `g` prefixes, including `greadelf` and `gobjdump`. Perfetto’s tools output adds `trace_processor_shell`, `tracebox`, and `traceconv`. Linux adds BOLT and system profilers. Kernel features and permissions still govern tracing. |
| SystemVerilog and shaders | `slang-server` and `slang-format` are separate from `slang`. Select one language server per editor project. Use `glslc`, `glslangValidator`, `spirv-as`, `spirv-cross`, and `llvm-spirv` for shader workflows. |
| Rust | `cargo-binutils` uses the project toolchain’s `llvm-tools` component. `cargo-pgo`, `cargo-llvm-lines`, `critcmp`, and the Measureme commands support profiling. Use `bindgen` for Rust bindings and `cbindgen` for C headers. The retired `cargo-sweep` has no alias. Review targets before using `cargo-clean-all`. |
| Other languages | Use `gotestsum`, `dotnet`, `ocamllsp`, `luajit`, `wasmtime`, `wat2wasm`, and `wasm2wat`. Corepack exposes only `corepack`, leaving the normal Node package managers in place. TypeScript checks can use `oxlint` and `tsgolint`. The debugger command is `js-debug`. |

These selections add no account, background server, hook, or system permission.
The tools keep their own project and user configuration. Installing the group
does not start a service, enable hooks, run cleanup, or download a project toolchain.
Use `setup tools --commands TERM` to see commands from the installed generation.

## Version-specific build fixes

[Conan 2.36](https://github.com/conan-io/conan/blob/2.36.0/conan/api/subapi/cache.py)
uses the same temporary filename for concurrent cache saves. The package patch
gives each save a private directory and preserves the archive format. This
[release](https://github.com/conan-io/conan/blob/2.36.0/conans/requirements.txt)
supports Python 3.14 without a private python-dateutil downgrade.
The macOS install-name test uses the CMake supplied by Nix through Conan’s
`test/conftest_user.py` option. This keeps the test independent of the
upstream CI runner’s application directory.
On a version bump, run its parallel cache tests and check that a saved archive
restores into a clean cache.

[Tokio Console 0.1.14](https://github.com/tokio-rs/console/blob/tokio-console-v0.1.14/tokio-console/tests/cli-ui.rs)
guesses the CLI path from the build directory. Its integration test uses
[Cargo's executable path](https://doc.rust-lang.org/cargo/reference/environment-variables.html#environment-variables-cargo-sets-for-crates)
so both the help and README snapshots run with nested build directories.
The adjustment affects tests only. Both version guards expire on an upgrade.

On Apple silicon, [Slang Server 0.3.1](https://github.com/hudson-trading/slang-server/releases/tag/v0.3.1)
uses C++20 headers and has no module imports. Its build skips
[CMake’s module scan](https://cmake.org/cmake/help/latest/variable/CMAKE_CXX_SCAN_FOR_MODULES.html)
because the scanner and compiler disagree about the precompiled header’s stack
protection flags. The compiler keeps stack protection and precompiled headers.
Review this setting if a future release uses C++ modules.

## Project-specific overrides

In a project shell, select SDK inputs explicitly. This keeps the default SDK
and compiler search paths unchanged for other projects. To use only some
libraries, select those inputs directly from Nixpkgs.

```nix
{ pkgs }:
let
  extra = import ./development/groups/expanded.nix { inherit pkgs; };
in pkgs.mkShell {
  buildInputs = extra.sdkInputs;
}
```

The SDK inputs include OpenMP, OpenCL headers, GLFW, FFTW, Cairo and Pango.
Apple silicon adds MoltenVK. For a project that needs GCC 13, set
`withGcc13 = true;` on the import and include `extra.packages` in
`nativeBuildInputs`. The names are `gcc-13` and `g++-13`. The Linux default
includes them. The Mac default avoids pulling an additional compiler build.

## Verify a selection

From the repository root, evaluate both systems without building or starting the tools.

```sh
nix eval --offline --impure --json --expr '
  let src = import ./nix/test-nixpkgs.nix;
  in src.lib.genAttrs [ "aarch64-darwin" "x86_64-linux" ] (system:
    import ./development/groups/expanded-test.nix {
      pkgs = import src { inherit system; overlays = [ (import ./development/darwin-overlay.nix) ]; };
    })'
```

The evaluation rejects duplicate expected names, reserved command names,
unsupported outputs and missing mandatory entries. For a native check,
build the test on each platform. It merges the packages and checks every
expected command path. It also saves and restores a synthetic Conan recipe
in the build sandbox, checking that another file in the temporary directory
survives the save. It never uses your personal Conan cache.

```sh
nix build --impure --no-link --expr '
  import ./development/groups/expanded-test.nix {
    pkgs = import (import ./nix/test-nixpkgs.nix) {
      system = builtins.currentSystem;
      overlays = [ (import ./development/darwin-overlay.nix) ];
    };
    verifyLinks = true;
  }'
```

Check the complete consumer build for overlaps with other groups. To revert,
remove `expanded` from the development selection and rebuild. Existing source
trees, package caches and project settings stay in their original locations.
