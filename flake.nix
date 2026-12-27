{
  description = "Opinionated, composable tools for developer workstations";
  inputs.nixpkgs.url = "https://channels.nixos.org/nixpkgs-unstable/nixexprs.tar.xz";
  outputs = { self, nixpkgs }:
    let
      each = nixpkgs.lib.genAttrs [ "aarch64-darwin" "x86_64-linux" ];
    in {
      lib.mkProfile = import ./nix/profile.nix;
      homeManagerModules.default = import ./nix/home.nix;
      packages = each (system: let pkgs = import nixpkgs { inherit system; }; in rec {
        setup = import ./nix/cli.nix { inherit pkgs; };
        default = setup;
      });
      checks = each (system:
        let
          pkgs = import nixpkgs { inherit system; };
          profile = self.lib.mkProfile { inherit pkgs; };
        in {
          inherit (self.packages.${system}) setup;
          inventory = pkgs.writeText "inventory.json" (builtins.deepSeq profile.files (builtins.toJSON profile.inventory));
        });
      devShells = each (system: let pkgs = import nixpkgs { inherit system; }; in {
        default = pkgs.mkShell { packages = with pkgs; [ rustc cargo clippy rustfmt just python3 mdbook git tmux openssh ]; };
      });
    };
}
