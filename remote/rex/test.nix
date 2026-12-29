let
  profile = system: options: import ./default.nix ({
    pkgs.stdenv.hostPlatform.system = system;
    package = "rex-test";
    vendor = ./.;
  } // options);
  off = profile "aarch64-darwin" {};
  mac = profile "aarch64-darwin" { enable = true; };
  linux = profile "x86_64-linux" { enable = true; };
  invalid = builtins.tryEval (profile "x86_64-darwin" { enable = true; });
in
assert off == { packages = []; files = {}; homeManager = {}; };
assert mac.packages == [ "rex-test" ] && mac.files == {} && mac.homeManager == {};
assert linux.packages == [ "rex-test" ] && linux.files == {};
assert linux.homeManager.services.rex.enable;
assert !linux.homeManager.services.rex.tailscale.enable;
assert linux.homeManager.services.rex.extraListen == [];
assert linux.homeManager.programs.rex.package == "rex-test";
assert !invalid.success;
true
