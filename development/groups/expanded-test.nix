# Evaluate the command contract on both platforms. Build the returned check on
# the corresponding host to check every installed path, including secondary tools.
{ pkgs, withGcc13 ? pkgs.stdenv.hostPlatform.isLinux, verifyLinks ? false }:
let
  inherit (pkgs) lib;
  host = pkgs.stdenv.hostPlatform;
  selection = import ./expanded.nix { inherit pkgs withGcc13; };
  inherit (selection) packages;
  conan = (lib.findFirst (p: lib.getName p == "conan") null packages).workstationReference;
  server = (lib.findFirst (p: lib.getName p == "slang-server") null packages).workstationReference;
  console = lib.findFirst (p: lib.getName p == "tokio-console") null packages;
  alive = lib.findFirst (p: lib.getName p == "alive2") null packages;
  # Include the primary providers most likely to be shadowed by an extra.
  primary = with pkgs; [
    llvmPackages.llvm llvmPackages.clang llvmPackages.clang-tools llvmPackages.mlir
    perfetto sv-lang nodejs_26 pnpm lua rustup go wasm-tools binaryen
    (import ./bazel.nix { inherit pkgs; })
  ];
  additionalNames = {
    cc65 = [ "cc65" "cl65" ];
    csmith = [ "csmith" ];
    inferno = [ "inferno-flamegraph" ];
    alive2 = [ "alive" "alive-tv" "alive-jobserver" ];
    perfetto = [ "trace_processor_shell" "traceconv" "tracebox" ];
    glslang = [ "glslang" "glslangValidator" ];
    spirv-tools = [ "spirv-as" "spirv-dis" ];
    cargo-binutils = [ "cargo-objdump" "rust-objdump" ];
    cargo-pgo = [ "cargo-pgo" ];
    wabt = [ "wat2wasm" "wasm2wat" ];
    opam = [ "opam" ];
    ocaml = [ "ocaml" ];
    bolt = [ "llvm-bolt" ];
    cvise = [ "cvise" ];
    elfutils = [ "eu-readelf" ];
    pax-utils = [ "scanelf" ];
    vulkan-tools = [ "vulkaninfo" ];
  };
  expected = lib.concatMap (p:
    p.exportedCommands or (additionalNames.${lib.getName p} or [ p.meta.mainProgram ])
  ) packages;
  reserved = [
    "as" "ar" "cc" "c++" "ld" "nm" "strip" "clang" "clang++" "clangd"
    "llvm-tblgen" "slang" "bazel" "make" "lua" "npm" "npx" "pnpm" "cargo"
    "rustc" "rustup" "go" "perfetto"
  ];
  collisionFree = names:
    lib.unique names == names && lib.intersectLists reserved names == [];
  combined = pkgs.buildEnv {
    name = "expanded-development-links";
    paths = primary ++ packages;
    ignoreCollisions = false;
  };
in
assert lib.all (p: lib.meta.availableOn host p && !(p.meta.broken or false)) (packages ++ selection.sdkInputs);
assert lib.all (p: builtins.isString p.drvPath) (packages ++ selection.sdkInputs);
assert lib.unique (map (p: p.outPath) packages) == map (p: p.outPath) packages;
# The build platform can select LLVM's dev output for headers and libraries.
# Compare derivations, not output paths, across the split package.
assert alive.version == "21.0" -> (
  lib.any (p: p.drvPath == pkgs.llvmPackages_21.llvm.drvPath) alive.buildInputs
  && !(lib.any (p: p.drvPath == pkgs.llvmPackages_21.llvm.drvPath) packages)
);
# Test-path and scratch-directory fixes must preserve the upstream checks.
assert console.doCheck && console.checkFlags == pkgs.tokio-console.checkFlags;
assert server.doInstallCheck;
assert (server.hardeningDisable or []) == (pkgs.slang-server.hardeningDisable or []);
assert lib.all (flag: builtins.elem flag server.cmakeFlags) pkgs.slang-server.cmakeFlags;
assert host.isLinux -> server.drvPath == pkgs.slang-server.drvPath;
assert conan.doInstallCheck;
assert conan.pythonRelaxDeps == pkgs.conan.pythonRelaxDeps;
assert conan.pythonImportsCheck == pkgs.conan.pythonImportsCheck;
assert conan.disabledTests == pkgs.conan.disabledTests;
assert conan.disabledTestPaths == pkgs.conan.disabledTestPaths;
assert lib.versionAtLeast conan.version "2.36.0";
assert conan.version == "2.36.0" -> builtins.elem pkgs.python3Packages.truststore conan.dependencies;
assert collisionFree expected;
assert !(collisionFree (expected ++ [ "cc" ]));
assert !(collisionFree (expected ++ [ "slang-format" ]));
assert builtins.elem "gcc-13" expected == withGcc13;
assert builtins.elem "llvm-bolt" expected == host.isLinux;
assert builtins.elem "bazelisk" expected == host.isDarwin;
assert lib.all (n: builtins.elem n expected) [
  "mlir-tblgen" "clang-tblgen" "diagtool" "pp-trace" "llvm-lit"
  "slang-server" "slang-format" "tsgolint" "corepack" "cbindgen" "ibazel"
  "conan" "tokio-console"
];
if !verifyLinks then true else pkgs.runCommand "check-expanded-development" {
  passthru.expectedCommands = expected;
} ''
  for name in ${lib.escapeShellArgs expected}; do
    test -x "${combined}/bin/$name" || { echo "Missing $name" >&2; exit 1; }
  done

  # Detect the cache race deterministically. A different process may own a
  # file with the old shared name even when this is the only active export.
  export HOME="$PWD/home" TMPDIR="$PWD/scratch" CONAN_HOME="$PWD/initial"
  mkdir "$HOME" "$TMPDIR"
  printf 'unrelated\n' > "$TMPDIR/pkglist.json"
  printf 'from conan import ConanFile\nclass Example(ConanFile):\n    name = "example"\n    version = "1.0"\n' > conanfile.py
  ${combined}/bin/conan export .
  ${combined}/bin/conan cache save 'example/*' --file=example.tgz
  grep -Fxq unrelated "$TMPDIR/pkglist.json"
  export CONAN_HOME="$PWD/restored"
  ${combined}/bin/conan cache restore example.tgz
  ${combined}/bin/conan list 'example/*' 2>&1 | grep -F 'example/1.0'
  touch "$out"
''
