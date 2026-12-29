{
  description = "Example personal workstation";
  inputs.nixpkgs.url = "https://channels.nixos.org/nixpkgs-unstable/nixexprs.tar.xz";
  outputs = { nixpkgs, ... }:
    let
      source = builtins.fromJSON (builtins.readFile ./source.json);
      mk = system: import ./utils/nix/profile.nix {
        pkgs = import nixpkgs { inherit system; };
        inherit (source) revision sourceTimestamp;
        host = "example";
        enable = [ "shell" "git" "agents" "monitoring" "remote" ];
      };
    in {
      agentPreviews = nixpkgs.lib.genAttrs [ "aarch64-darwin" "x86_64-linux" ]
        (system: import ./utils/nix/agent-preview.nix {
          inherit (nixpkgs) lib;
          inherit (mk system) files;
        });
      inventories = nixpkgs.lib.genAttrs [ "aarch64-darwin" "x86_64-linux" ]
        (system: (mk system).inventory);
    };
}
