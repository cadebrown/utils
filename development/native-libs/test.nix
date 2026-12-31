{ pkgs }:
let
  inherit (pkgs) lib;
  group = import ../groups/expanded.nix { inherit pkgs; };
  launch = import ./. {
    inherit pkgs;
    inherit (group) sdkInputs;
  };
in
assert lib.all (p: lib.meta.availableOn pkgs.stdenv.hostPlatform p && !(p.meta.broken or false)) (
  group.sdkInputs
  ++ [
    pkgs.vulkan-loader
    pkgs.vulkan-headers
  ]
);
pkgs.runCommand "check-native-libs" { } ''
  mkdir -p "$TMPDIR/test home"
  run() {
    env -i HOME="$TMPDIR/test home" TMPDIR="$TMPDIR" PATH="${pkgs.coreutils}/bin" \
      ${lib.getExe launch} "$@"
  }
  run --help
  test "$(run --version)" = "native-libs ${launch.version}"
  if run -- ${pkgs.runtimeShell} -c "exit 42"; then exit 1; else test "$?" = 42; fi
  if run --; then exit 1; else test "$?" = 2; fi
  test "$(run -- printf '%s' 'two words')" = 'two words'
  run -- pkg-config --modversion cairo pangocairo pango fftw3 glfw3 OpenCL-Headers vulkan
  run -- pkg-config --static --libs cairo pangocairo pango >/dev/null
  # CMake can compensate for missing flags on Darwin. Check bare Clang too.
  run -- clang -fopenmp ${./probe/sum.c} -x c - -o direct <<'EOF'
  int parallel_sum(void);
  int main(void) { return parallel_sum() != 10; }
  EOF
  OMP_NUM_THREADS=2 ./direct
  ${lib.optionalString pkgs.stdenv.hostPlatform.isDarwin ''
    run -- ${pkgs.runtimeShell} -c 'test -r "$VK_DRIVER_FILES"'
  ''}
  run --check
  touch "$out"
''
