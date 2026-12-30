{ pkgs }:
let
  # Clang 23 adds SDKSettings.json to dependency files, which Bazel rejects.
  affected = pkgs.stdenv.hostPlatform.system == "aarch64-darwin" && pkgs.bazel_9.version == "9.3.3";
in
if affected then
  (pkgs.bazel_9.override { stdenv = pkgs.llvmPackages_22.stdenv; }).overrideAttrs (old: {
    # Bazel's bootstrap otherwise ignores Nix's requested build parallelism.
    preBuild = (old.preBuild or "") + ''
      if [ "$NIX_BUILD_CORES" -gt 0 ]; then
        export DIST_BOOTSTRAP_ARGS="''${DIST_BOOTSTRAP_ARGS:-} --jobs=$NIX_BUILD_CORES"
      fi
    '';
  })
else pkgs.bazel_9
