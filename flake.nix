{
  description = "Opinionated, composable tools for developer workstations";
  inputs.nixpkgs.url = "https://channels.nixos.org/nixpkgs-unstable/nixexprs.tar.xz";
  outputs = { self, nixpkgs }:
    let
      each = nixpkgs.lib.genAttrs [ "aarch64-darwin" "x86_64-linux" ];
    in {
      lib.mkProfile = import ./nix/profile.nix;
      lib.workstationDefaults = import ./nix/workstation-defaults.nix;
      overlays.workstation-darwin = import ./development/darwin-overlay.nix;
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
          environment = import ./nix/check-environment.nix { inherit pkgs; inherit (self.packages.${system}) setup; };
          profile-links = import ./development/check-profile-links.nix { inherit pkgs; };
          shells = import ./shell/check.nix { inherit pkgs; };
          inventory = pkgs.writeText "inventory.json" (builtins.deepSeq profile.files (builtins.toJSON profile.inventory));
        } // pkgs.lib.optionalAttrs pkgs.stdenv.hostPlatform.isDarwin {
          app-origins = import ./desktop/macos/app-origins {
            inherit pkgs;
            systemApps = import ./desktop/macos/app-origins/system-apps.nix { inherit pkgs; };
          };
          # Only the metadata and command are needed for the negative tests.
          # No vendor DMGs, credentials or user data enter this build.
          mac-apps = let
            testPkgs = import nixpkgs {
              inherit system;
              config.allowUnfreePredicate = p: pkgs.lib.getName p == "ollama";
            };
          in assert import ./desktop/macos/managed-apps/test-portfolio.nix { pkgs = testPkgs; };
            builtins.head (import ./desktop/macos/managed-apps/portfolio.nix { inherit pkgs; }).packages;
        } // pkgs.lib.optionalAttrs pkgs.stdenv.hostPlatform.isLinux {
          firefox-extensions = import ./desktop/linux/test-firefox.nix { inherit pkgs; };
          gnome-keyring = import ./desktop/linux/test-gnome-keyring.nix { inherit pkgs; };
          clipboard = import ./desktop/clipboard/linux/check.nix { inherit pkgs; };
          document-types = (import ./editors/openers { inherit pkgs; }).package;
          niri = let
            file = options: pkgs.writeText "keyboard.kdl" (import ./desktop/render.nix options).niri;
          in pkgs.runCommand "niri-config-check" { nativeBuildInputs = [ pkgs.niri ]; } ''
            niri validate -c ${file {}}
            niri validate -c ${file { clipboardHistory = true; }}
            niri validate -c ${file { workstation = true; clipboardHistory = true; }}
            touch "$out"
          '';
        });
      devShells = each (system: let pkgs = import nixpkgs { inherit system; }; in {
        default = pkgs.mkShell { packages = with pkgs; [ rustc cargo clippy rustfmt just python3 mdbook git git-lfs delta difftastic jq tmux openssh zsh lua5_4 nodejs ]
          ++ pkgs.lib.optionals pkgs.stdenv.hostPlatform.isLinux [
            pkgs.xdg-utils pkgs.shared-mime-info pkgs.file pkgs.perlPackages.FileMimeInfo
          ];
          shellHook = pkgs.lib.optionalString pkgs.stdenv.hostPlatform.isLinux ''
            export SETUP_TEST_XDG_DATA="${pkgs.shared-mime-info}/share"
          ''; };
      });
    };
}
