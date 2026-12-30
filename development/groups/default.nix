# Each file owns one independently selectable set and its agent guidance.
{ pkgs, acceleration, fullDocs ? true }:
pkgs.lib.genAttrs [
  "math" "proofs" "publishing" "research" "localML" "quality"
  "releaseTools" "buildTools" "hdl" "creative" "compilerExtras"
  "languageExtras" "serviceTools"
] (name: import (./. + "/${name}.nix") { inherit pkgs acceleration fullDocs; })
