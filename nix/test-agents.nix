{ pkgs }:
let
  inherit (pkgs) lib;
  services = import ../integrations/agent-services.nix {
    inherit pkgs;
    enable = [ "openaiDeveloperDocs" "nixos" "lean-lsp" "playwright" ];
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
assert names catalog.languages == [ "lean" "ruff" "ty" ];
assert builtins.length (names catalog.clients) == 15;
assert builtins.length (names catalog.roles) == 12;
assert names catalog.servers == names codex.mcp_servers;
assert codex.mcp_servers.playwright.args == [ "--headless" "--isolated" ];
assert role.model_reasoning_effort == "high" && !(role ? model) && !(role.mcp_servers ? nixos);
assert role.mcp_servers.playwright.enabled == false;
assert catalog.skills ? ty && catalog.skills ? uv;
assert names selected.skillSources == [ ".claude/skills/ty" ".claude/skills/uv" ];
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
