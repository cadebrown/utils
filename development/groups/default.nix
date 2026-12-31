# Each file owns one independently selectable set and its agent guidance.
{ pkgs, acceleration, fullDocs ? true, mlxMacOSMajor ? 15 }:
pkgs.lib.genAttrs [
  "math" "proofs" "publishing" "research" "localML" "quality"
  "releaseTools" "buildTools" "hdl" "creative" "compilerExtras"
  "languageExtras" "serviceTools" "portable" "expanded"
] (name: import (./. + "/${name}.nix") ({ inherit pkgs acceleration fullDocs; }
    // pkgs.lib.optionalAttrs (name == "localML") { inherit mlxMacOSMajor; }))
