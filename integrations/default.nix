{
  pkgs,
  skillRoots ? [ ".agents" ".claude" ],
  withGoogle ? false,
  withGoogleCloud ? false,
  withCloudflareInventory ? true,
  history ? {},
  ...
}:
let
  skills = import ../nix/skills.nix {
    roots = skillRoots;
    entries = lib.genAttrs ([ "workspace-access" "cloudflare-dev" "conversation-search" ]
      ++ lib.optional withGoogleCloud "google-cloud") (name: {
      "SKILL.md" = builtins.readFile (./skills + "/${name}/SKILL.md");
    });
  };
  inherit (pkgs) lib;
  selection = import ./history.nix history;
  memex = pkgs.callPackage ./memex.nix {};
in
{
  packages = [
    pkgs.cf
    pkgs.cloudflared
    memex
  ] ++ lib.optional withCloudflareInventory (pkgs.callPackage ./cloudflare { })
    ++ lib.optional withGoogle (pkgs.callPackage ./gwscli.nix { })
    ++ lib.optional withGoogleCloud pkgs.google-cloud-sdk;

  history = selection // { package = memex; };
  files = {
    ".memex/config.toml" = selection.config;
    ".config/agents/integrations.md" = builtins.readFile ./README.md;
    ".config/agents/mcp-endpoints.json" = builtins.readFile ./mcp-endpoints.json;
    ".config/agents/discover-workspace.sh" = builtins.readFile ./discover-workspace.sh;
  } // skills.files;
  skillDescriptions = skills.descriptions;
}
