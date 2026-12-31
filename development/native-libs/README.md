# Build a scientific or graphics project

Use `native-libs` for a quick experiment when an ordinary shell has the
compiler but cannot find a header or library. The package keeps its SDKs in
the Nix store. Running a command needs no checkout, network access or service.

```sh
native-libs --check
native-libs -- pkg-config --modversion glfw3 fftw3 cairo pango pangocairo OpenCL-Headers vulkan
native-libs -- cmake -S . -B build/native -G Ninja
native-libs -- cmake --build build/native
```

Use a fresh build directory so CMake can detect the selected compiler.
An interactive terminal can run `native-libs` alone for a Zsh session
without user startup files. Use `exit` to return. For an agent or a script,
`--` runs the exact command and arguments and returns its exit status.
Bad usage exits 2. `--version` identifies the launcher.

## What changes in the child process

- The launcher places pinned Clang, CMake, Ninja, Bash, pkg-config, glslang
  and shaderc first on `PATH`. It sets `CC`, `CXX` and `PKG_CONFIG`.
- `CMAKE_PREFIX_PATH` covers the development and library outputs.
  `PKG_CONFIG_PATH` includes propagated headers and the private dependencies
  [FindPkgConfig](https://cmake.org/cmake/help/latest/module/FindPkgConfig.html)
  inspects when resolving Cairo and Pango.
- `CPATH` and `LIBRARY_PATH` expose the split LLVM
  [OpenMP](https://cmake.org/cmake/help/latest/module/FindOpenMP.html)
  header and runtime to Clang. Other headers come through the project’s
  CMake targets and pkg-config flags.
- On macOS `VK_DRIVER_FILES` points at the pinned MoltenVK driver manifest.
  The loader and [Vulkan targets](https://cmake.org/cmake/help/latest/module/FindVulkan.html)
  are separate. Linux retains the machine's graphics driver selection.

These variables replace existing values for this invocation. The launcher
inherits the rest of the calling environment and leaves the parent alone.
A project with its own pinned shell should use its own dependencies. To
extend this set, pass the `sdkInputs` list from
[the expanded group](../groups/expanded.nix) plus project-specific inputs
when importing this package. Libraries added that way are also available
to CMake and pkg-config.

## Check the package

The [example](probe/CMakeLists.txt) discovers the [OpenCL headers](https://github.com/KhronosGroup/OpenCL-Headers),
GLFW, FFTW, Vulkan, Cairo, Pango and OpenMP. `--check` compiles C and C++
in a temporary directory with one Ninja job. The program checks an OpenMP
sum and an FFT result, both 10. It opens no window and exercises no GPU.
An OpenCL platform, Vulkan device or usable display needs a separate check.
The test selects Ninja only for its own build.

Run this from the public repository for a clean Nix build on the current host.
Cached inputs are required for offline operation.

```sh
nix build --offline --impure --no-link --expr '
  let pkgs = import (import ./nix/test-nixpkgs.nix) { system = builtins.currentSystem; };
  in import ./development/native-libs/test.nix { inherit pkgs; }'
```
