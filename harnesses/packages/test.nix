{ pkgs }:
let
  packages = enable: import ./default.nix { inherit pkgs enable; };
  names = xs: map (p: p.pname) xs;
  bad = builtins.tryEval (builtins.length (packages [ "unknown" ]));
  unsupportedPkgs = pkgs // { stdenv = pkgs.stdenv // { hostPlatform = pkgs.stdenv.hostPlatform // { system = "aarch64-linux"; }; }; };
  unsupported = builtins.tryEval (builtins.length (import ./default.nix { pkgs = unsupportedPkgs; enable = [ "kimi" ]; }));
in
assert packages [ ] == [ ];
assert names (packages [ "kimi" "kimi" ]) == [ "kimi-code" ];
assert names (packages [ "kimi" "devin" ]) == [ "kimi-code" "devin-cli" ];
assert !bad.success;
assert !unsupported.success;
true
