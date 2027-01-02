# Render files and a routing table only. Selecting a client never starts it.
{ shared, delegation, servers, opencodeMajor ? 2 }:
let
  inherit (builtins) attrNames concatStringsSep filter foldl' listToAttrs map
    mapAttrs removeAttrs replaceStrings toJSON;
  desired = ".config/setup/desired/";
  templates = ".config/setup/templates/";
  vscodeGuide = templates + "vscode/.github/copilot-instructions.md";
  cursorGuide = templates + "cursor/AGENTS.md";
  guide = title: note: shared + delegation + ''

    ## ${title}

    Treat role names as descriptions of work. Delegate only through available, authorized tools. If a role is missing, do the work directly. ${note}
  '';
  instructions = {
    ".gemini/GEMINI.md" = guide "Gemini and Antigravity"
      "Check which client, workspace rules and MCP servers are active. A setting in one client may have no effect in the other.";
    ".config/zed/AGENTS.md" = guide "Zed Agent"
      "Check the active agent profile and its tool permissions. External agents may load their own instructions.";
    ".kimi-code/AGENTS.md" = guide "Kimi Code"
      "Check the active data directory, provider and project trust before using a server.";
    ".config/devin/AGENTS.md" = guide "Devin CLI"
      "Check the current checkout and any imported rules. Keep local actions distinct from remote sessions.";
    ".grok/AGENTS.md" = guide "Grok Build terminal"
      "Check the selected project and any imported rules or servers before starting a task.";
    ".copilot/copilot-instructions.md" = guide "GitHub Copilot CLI"
      "Check the session's trusted directories and allowed tools. Pass relevant project constraints to subagents.";
    ${vscodeGuide} = guide "Copilot in VS Code"
      "Check the active workspace, agent and tool selection. Respect workspace trust and any narrower folder instructions.";
    ${cursorGuide} = guide "Grok Build editor"
      "Check which workspace and execution host are active. Hosted agents may have different rules and servers.";
  };

  # Keep references literal until the client resolves its own environment.
  shell = name: "$" + "{${name}}";
  editor = name: shell "env:${name}";
  openCode = name: "{env:${name}}";
  variables = ref: s: listToAttrs (map (name: { inherit name; value = ref name; }) (s.envVars or [ ]));
  auth = ref: s: if s ? bearerTokenEnvVar then {
    headers.Authorization = "Bearer ${ref s.bearerTokenEnvVar}";
  } else { };
  standard = ref: s:
    if s ? command then {
      inherit (s) command;
      args = s.args or [ ];
    } // (if (s.envVars or [ ]) == [ ] then { } else { env = variables ref s; })
    else { inherit (s) url; } // auth ref s;
  typed = ref: local: s: standard ref s // { type = if s ? command then local else "http"; };
  # A server that reuses a CLI sign-in cannot carry a token in a settings file.
  # Clients without a header command reach it through the local stdio bridge.
  inherit (import ../integrations/cli-auth.nix) resolve;
  proxied = name: s: if s ? cliAuth
    then { command = "setup"; args = [ "agents" "mcp-proxy" (resolve name s) ]; } else s;
  entries = convert: mapAttrs (name: s: convert (proxied name s));
  document = convert: selected: { mcpServers = entries convert selected; };
  openCodeServer = s:
    if s ? command then
      ({
        type = "local";
        command = [ s.command ] ++ (s.args or [ ]);
        environment = variables openCode s;
      } // (if opencodeMajor == 2 && s ? protocol then { inherit (s) protocol; } else { }))
    else ({ type = "remote"; inherit (s) url; } // auth openCode s
      // (if s ? bearerTokenEnvVar then { oauth = false; } else { }));
  # Grok expands shell-style references. Dotted assignments keep each table
  # independent, even when a server or variable has a hyphen in its name.
  grokTable = name: s:
    "[mcp_servers.${toJSON name}]\n" +
    (if s ? command then
      "command = ${toJSON s.command}\nargs = ${toJSON (s.args or [ ])}\n" +
      concatStringsSep "" (map (key: "env.${toJSON key} = ${toJSON (shell key)}\n")
        (attrNames (variables shell s)))
    else
      "url = ${toJSON s.url}\n" +
      (if s ? bearerTokenEnvVar then
        "headers.Authorization = ${toJSON (auth shell s).headers.Authorization}\n"
      else if s ? cliAuth then
        "headers_helper = ${toJSON ("setup agents mcp-header " + s.cliAuth)}\n"
      else ""));
  # Grok can run a header command, so it keeps the hosted URL and does not use the stdio bridge.
  grok = selected: if selected == { } then "[mcp_servers]\n" else
    concatStringsSep "\n" (map (name: grokTable name selected.${name}) (attrNames selected));

  # Skipping an entry is safer than silently discarding a required credential.
  localLimit = s: if (s.envVars or [ ]) != [ ] then
    "No verified syntax for passing named environment variables to this command." else null;
  credentialLimit = _: s: if s ? bearerTokenEnvVar then
    "No verified bearer token reference for this settings file." else localLimit s;
  piName = replaceStrings [ "-" ] [ "_" ];
  piLimit = name: _: if builtins.any (other: other != name && piName other == piName name)
    (attrNames servers) then "Pi treats hyphens and underscores as equivalent. Rename one of the conflicting servers." else null;
  route = { guidance, target, preview, limitations, scope ? "user",
            omit ? _: _: null, render ? null }:
    let
      reasons = mapAttrs omit servers;
      omitted = removeAttrs reasons (filter (key: reasons.${key} == null) (attrNames reasons));
      selected = removeAttrs servers (attrNames omitted);
      mcp = desired + preview;
      content = if render == null then null else render selected;
    in {
      client = {
        inherit guidance scope target mcp omitted limitations;
        status = if omitted == { } then "preview" else "partial";
      };
      # Codex and Claude previews are already produced by settings.nix.
      files = if render == null then { } else {
        ${mcp} = if builtins.isString content then content else toJSON content + "\n";
      };
    };
  routes = {
    codex = route {
      guidance = ".codex/AGENTS.md";
      target = ".codex/config.toml";
      preview = "codex.toml";
      limitations = "The same preview also contains Codex preferences.";
    };
    claude-code = route {
      guidance = ".claude/CLAUDE.md";
      target = "claude --mcp-config";
      preview = "claude-mcp.json";
      limitations = "Pass this document explicitly in a trusted workspace. Keep login state separate.";
    };
    cursor = route {
      guidance = cursorGuide;
      scope = "project";
      target = ".cursor/mcp.json";
      preview = "cursor-mcp.json";
      render = document (standard editor);
      limitations = "Use the project template if the client ignores the home rule. Hosted agents have a separate configuration.";
    };
    opencode = route {
      guidance = ".config/opencode/AGENTS.md";
      target = ".config/opencode/opencode.json";
      preview = "opencode-mcp.json";
      render = selected: let records = entries openCodeServer selected; in {
        mcp = if opencodeMajor == 1 then records else { servers = records; };
      };
      limitations = "Targets OpenCode ${toString opencodeMajor}.x. Verify the major version before merging.";
    };
    pi-coding-agent = route {
      guidance = ".pi/agent/AGENTS.md";
      target = ".pi/agent/mcp.json";
      preview = "pi-mcp.json";
      render = document (standard shell);
      omit = piLimit;
      limitations = "Requires built-in MCP support. An extension can replace it in interactive sessions.";
    };
    vscode = route {
      guidance = vscodeGuide;
      scope = "project";
      target = "MCP: Open User Configuration";
      preview = "vscode-mcp.json";
      render = selected: { servers = entries (typed editor "stdio") selected; };
      limitations = "Use the active profile's mcp.json or review .vscode/mcp.json in the workspace. Check the selected agent.";
    };
    copilot = route {
      guidance = ".copilot/copilot-instructions.md";
      target = ".copilot/mcp-config.json";
      preview = "copilot-mcp.json";
      render = document (typed shell "local");
      limitations = "For Copilot CLI. Check project overrides and the effective tool policy.";
    };
    gemini-cli = route {
      guidance = ".gemini/GEMINI.md";
      target = ".gemini/settings.json";
      preview = "gemini-mcp.json";
      render = document (s: if s ? command then standard shell s else { httpUrl = s.url; } // auth shell s);
      limitations = "Gemini CLI uses httpUrl for streaming HTTP. Account availability varies.";
    };
    antigravity = route {
      guidance = ".gemini/GEMINI.md";
      target = ".gemini/config/mcp_config.json";
      preview = "antigravity-mcp.json";
      render = document (s: if s ? command then standard shell s else { serverUrl = s.url; });
      omit = credentialLimit;
      limitations = "Current IDE and CLI share one global file. Review omitted entries with the client's credential settings.";
    };
    zed = route {
      guidance = ".config/zed/AGENTS.md";
      target = ".config/zed/settings.json";
      preview = "zed-mcp.json";
      render = selected: { context_servers = entries (standard shell) selected; };
      omit = credentialLimit;
      limitations = "Zed Agent reads personal instructions. External agents may use different configuration.";
    };
    kimi = route {
      guidance = ".kimi-code/AGENTS.md";
      target = ".kimi-code/mcp.json";
      preview = "kimi-mcp.json";
      render = document (s: if s ? command then standard shell s else removeAttrs s [ "cliAuth" ]);
      omit = _: localLimit;
      limitations = "Targets Kimi Code at its default data root. Check KIMI_CODE_HOME and older .kimi installations.";
    };
    devin = route {
      guidance = ".config/devin/AGENTS.md";
      target = ".config/devin/mcp_config.json";
      preview = "devin-mcp.json";
      render = document (standard editor);
      limitations = "For local Devin CLI. Check imported client files and project overrides before merging.";
    };
    grok-build = route {
      guidance = ".grok/AGENTS.md";
      target = ".grok/config.toml";
      preview = "grok-mcp.toml";
      render = grok;
      limitations = "For the terminal client. Check .cursor compatibility imports before adding duplicate servers.";
    };
  };
  clients = mapAttrs (_: r: r.client) routes // {
    antigravity-cli = routes.antigravity.client;
  };
in
# Force the shared registry checks even when this module is evaluated alone.
assert builtins.seq (import ./settings.nix { preferences = { }; inherit servers; }) true;
assert builtins.elem opencodeMajor [ 1 2 ];
{
  inherit clients;
  files = foldl' (files: item: files // item.files) instructions (builtins.attrValues routes) // {
    ".config/agents/clients.json" = toJSON clients + "\n";
  };
}
