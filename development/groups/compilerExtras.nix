{ pkgs, ... }:
let
  versioned = name: major: package: tools:
    pkgs.runCommand "${name}${major}-tools" {
      version = pkgs.lib.getVersion package;
      passthru.workstationReference = package;
      meta.description = "Versioned ${name} ${major} commands for side-by-side toolchain selection";
    } ''
      mkdir -p "$out/bin"
      ${pkgs.lib.concatMapStringsSep "\n" (tool: ''
        test -x ${package}/bin/${tool}
        ln -s ${package}/bin/${tool} "$out/bin/${tool}-${major}"
      '') tools}
    '';
in {
  description = "Versioned alternate Java, GCC, and LLVM command entry points.";
  workflow = "Select an alternate compiler explicitly with its versioned command while retaining the default toolchains. Use java-27 and javac-27 for JDK 27, gcc-14 or gcc-15 for GCC, and clang-20 through clang-22 for LLVM comparisons. Configure projects with the versioned commands when testing compatibility.";
  packages = [
    (versioned "jdk" "27" pkgs.jdk27 [ "java" "javac" "jar" "javadoc" "jshell" ])
    (versioned "gcc" "14" pkgs.gcc14 [ "gcc" "g++" ])
    (versioned "gcc" "15" pkgs.gcc15 [ "gcc" "g++" ])
    (versioned "clang" "20" pkgs.llvmPackages_20.clang [ "clang" "clang++" ])
    (versioned "clang" "21" pkgs.llvmPackages_21.clang [ "clang" "clang++" ])
    (versioned "clang" "22" pkgs.llvmPackages_22.clang [ "clang" "clang++" ])
  ];
  external = [];
}
