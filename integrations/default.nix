{
  pkgs,
  withGoogle ? false,
  ...
}:
let
  inherit (pkgs) lib;
  skill = name: map (base: {
    name = "${base}/skills/${name}/SKILL.md";
    value = builtins.readFile (./skills + "/${name}/SKILL.md");
  }) [ ".agents" ".claude" ];
in
{
  packages = [
    pkgs.cf
    pkgs.cloudflared
    (pkgs.callPackage ./memex.nix { })
  ] ++ lib.optional withGoogle (pkgs.callPackage ./gwscli.nix { });

  files = {
    ".memex/config.toml" = builtins.readFile ./memex.toml;
    ".config/agents/integrations.md" = builtins.readFile ./README.md;
    ".config/agents/mcp-endpoints.json" = builtins.readFile ./mcp-endpoints.json;
    ".config/agents/discover-workspace.sh" = builtins.readFile ./discover-workspace.sh;
  } // builtins.listToAttrs (builtins.concatMap skill [
    "workspace-access"
    "cloudflare-dev"
    "conversation-search"
  ]);
}
