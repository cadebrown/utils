{ pkgs, ... }:
let
  bazel = import ./bazel.nix { inherit pkgs; };
in
{
  description = "Build systems, compilation databases, and native analysis tools.";
  workflow = "Use Bazel and Buildtools for Bazel projects, or Autotools for projects that use configure scripts. Generate compilation databases with Bear or compiledb and inspect includes with IWYU. Use Perfetto for traces and rr or Valgrind for supported Linux debugging workflows.";
  packages = with pkgs; [ bazel bazel-buildtools autoconf automake libtool bison flex bear compiledb include-what-you-use perfetto ]
    ++ lib.optionals stdenv.hostPlatform.isLinux [ rr valgrind ];
  external = pkgs.lib.optionals (!pkgs.stdenv.hostPlatform.isLinux) [ "rr (Linux only)" "Valgrind (not supported on this Darwin selection)" ];
}
