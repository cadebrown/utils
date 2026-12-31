# Validate application selection without executing vendor software.
let
  nixpkgs = import ../nix/test-nixpkgs.nix;
  check = system:
    let
      pkgs = import nixpkgs { inherit system; };
      inherit (pkgs) lib;
      media = import ./. { inherit pkgs; };
      minimal = import ./. { inherit pkgs; withEditors = false; };
      creative = import ../development/groups/creative.nix { inherit pkgs; };
      app = name: builtins.filter (p: lib.getName p == name);
      chosen = name: version: packages:
        let matches = app name packages; in
        builtins.length matches == 1 && lib.versionAtLeast (builtins.head matches).version version;
      all = media.packages ++ creative.packages;
      audio = builtins.head (app "audacity" all);
    in
    assert chosen "obs-studio" "33.1.0" all;
    assert chosen "audacity" "4.0.2" all;
    assert app "audacity" minimal.packages == [];
    assert system != "x86_64-linux" || lib.versionAtLeast pkgs.audacity.version "4.0.2"
      || chosen "libsbsms" "2.3.0" audio.buildInputs;
    true;
in
assert import ../development/groups/studio/test-mlx.nix;
builtins.all check [ "aarch64-darwin" "x86_64-linux" ]
