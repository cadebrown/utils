{ pkgs }:
let
  inherit (pkgs) lib;
  reserved = builtins.fromJSON (builtins.readFile ../integrations/mcp-reserved.json);
  workstation = (import ../agents/workstation.nix { inherit pkgs; withOnePassword = true; }).servers
    // (import ../development/groups/serviceTools.nix { inherit pkgs; }).servers;
  services = import ../integrations/agent-services.nix {
    inherit pkgs;
    enable = [ "openaiDeveloperDocs" "nixos" "lean-lsp" "playwright"
      "cloud-run" "cloud-resmgr" "cloud-storage" "bigquery" ];
  };
  selected = import ./profile.nix {
    inherit pkgs;
    inherit (services) servers;
    extraPackages = services.packages;
    enable = [ "agents" "development" "media" "data" "integrations" ];
    options = {
      agents = {
        skillRoots = [ ".claude" ];
        upstreamSkills = [ "ty" "uv" ];
        roleSettings.researcher = { effort = "high"; servers = [ "nixos" ]; };
        events = { record = true; notify = true; };
      };
      integrations.history.sources = [ "codex" "claude" ];
      integrations.withGoogleCloud = true;
      development.enable = [ "python" "lean" ];
    };
  };
  preview = (import ./agent-preview.nix { inherit lib; inherit (selected) files; }).".config";
  catalog = (builtins.fromJSON preview.agents."catalog.json").sections;
  codex = builtins.fromTOML preview.setup.desired."codex.toml";
  role = builtins.fromTOML selected.files.".codex/agents/researcher.toml";
  names = builtins.attrNames;
  minimal = import ./profile.nix { inherit pkgs; enable = [ "agents" ]; };
  noAgents = import ./profile.nix { inherit pkgs; enable = [ "development" ]; };
  off = (import ./agent-preview.nix { inherit lib; inherit (minimal) files; }).".config";
  integrated = name: builtins.hasAttr ".claude/skills/${name}/SKILL.md" selected.files;
in
assert import ../harnesses/packages/test.nix { inherit pkgs; };
assert lib.all (name: (builtins.elem name reserved) == !(workstation.${name} ? cliAuth)) (names workstation);
assert names catalog.languages == [ "lean" "ruff" "ty" ];
assert names catalog.clients == names (builtins.fromJSON (builtins.readFile ../harnesses/registry.json));
assert catalog.clients ? grok-build && catalog.clients ? cursor && !(catalog.clients ? cursor-cli);
assert builtins.length (names catalog.roles) == 12;
assert names catalog.servers == names codex.mcp_servers;
assert codex.mcp_servers.playwright.args == [ "--headless" "--isolated" ];
assert lib.mapAttrs (_: s: s.url) (lib.filterAttrs (_: s: s ? http_headers_helper) codex.mcp_servers) == {
  cloud-storage = "https://storage.googleapis.com/storage/mcp";
  cloud-resmgr = "https://cloudresourcemanager.googleapis.com/mcp";
  cloud-run = "https://run.googleapis.com/mcp";
  bigquery = "https://bigquery.googleapis.com/mcp";
};
assert lib.all (name: codex.mcp_servers.${name}.http_headers_helper == "setup agents mcp-header google-cloud")
  [ "cloud-storage" "cloud-resmgr" "cloud-run" "bigquery" ];
assert !(codex.mcp_servers.openaiDeveloperDocs ? http_headers_helper);
assert integrated "google-cloud" && builtins.elem pkgs.google-cloud-sdk selected.packages;
assert !(builtins.elem pkgs.google-cloud-sdk (import ../integrations { inherit pkgs; }).packages);
assert role.model_reasoning_effort == "high" && !(role ? model) && !(role.mcp_servers ? nixos);
assert role.mcp_servers.playwright.enabled == false;
assert catalog.skills ? ty && catalog.skills ? uv;
assert names selected.skillSources == map (n: ".claude/skills/" + n) [
  "profile-agents" "profile-core" "profile-data" "profile-extras"
  "profile-integrations" "profile-lean" "profile-media" "profile-python" "ty" "uv"
];
assert catalog.skills ? profile-python && !(catalog.skills ? profile-git);
assert noAgents.skillSources == {};
assert lib.hasInfix "setup tools --commands" selected.files.".codex/AGENTS.md";
assert builtins.all integrated [ "deslop" "blender-batch" "workspace-access" "query-local-data" ];
assert selected.files ? ".claude/skills/blender-batch/scripts/inventory.py";
assert !(lib.any (lib.hasPrefix ".agents/skills/") (names selected.files));
assert lib.hasInfix "numpy" selected.files.".config/agents/environment.md";
assert selected.history.enabled && !minimal.history.enabled;
assert (builtins.fromJSON preview.setup.desired."codex-hooks.json") ? hooks.Stop;
assert (builtins.fromJSON preview.setup.desired."claude.json") ? hooks.Stop;
assert builtins.fromJSON off.setup.desired."codex-hooks.json" == {};
assert !(minimal.files ? ".config/agents/lsp/servers.json");
assert !(noAgents.files ? ".config/agents/catalog.json");
assert !(builtins.tryEval (import ../integrations/agent-services.nix { inherit pkgs; enable = [ "typo" ]; })).success;
{ inherit (pkgs.stdenv.hostPlatform) system; skills = builtins.length (names catalog.skills); }
