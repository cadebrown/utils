{
  pkgs,
  trusted ? false,
  nativeDelegation ? false,
  tools ? [ ],
  preferences ? { },
  servers ? { },
  packageNames ? [ "codex" "opencode" "pi-coding-agent" ],
  opencodeMajor ? 2,
  roleSettings ? {},
  excludedSkills ? [],
  skillRoots ? [ ".agents" ".claude" ],
  upstreamSkills ? [],
  extraSkills ? {},
  extraContext ? "",
  system ? "unspecified",
  acceleration ? "cpu",
  capabilities ? [],
  prerequisites ? [],
  versions ? {},
  python ? [],
  languages ? {},
  plugins ? {},
  events ? {},
  ...
}:
let
  inherit (builtins) attrNames concatMap concatStringsSep listToAttrs map readFile toJSON;
  roles = import ./roles.nix;
  hooks = import ./events.nix events;
  hookPath = ".config/setup/desired/claude-hooks.json";
  active = hooks ? ${hookPath};
  # Claude stores hooks inside settings. Reject two owners for Stop so a
  # separately supplied hook cannot be overwritten by a generated one.
  configured = if !active then preferences else
    assert !(preferences ? claude.hooks.Stop);
    preferences // {
      claude = (preferences.claude or {}) // {
        hooks = (preferences.claude.hooks or {}) // (builtins.fromJSON hooks.${hookPath}).hooks;
      };
    };
  desired = import ./settings.nix { inherit servers trusted; preferences = configured; };
  stopFiles = if active then hooks else {
    ".config/setup/desired/codex-hooks.json" = "{}\n";
  };
  names = attrNames roles;
  library = import ./library.nix {
    roots = skillRoots;
    excluded = excludedSkills;
    extras = extraSkills;
    upstream = if upstreamSkills == [] then { catalog = {}; sources = {}; }
      else import ./upstream { inherit pkgs; enable = upstreamSkills; };
  };
  adapters = import ./adapters.nix { inherit shared delegation servers opencodeMajor; };
  catalog = import ./catalog.nix {
    inherit roles servers languages plugins versions system acceleration capabilities prerequisites python extraContext;
    tools = inventory;
    skills = library.entries;
    inherit (adapters) clients;
  };
  file = name: value: { inherit name value; };
  packages = map (name: pkgs.${name}) packageNames;
  inventory = attrNames (listToAttrs (map (name: file name true) tools));
  commits = if trusted then ''
    For authorized implementation work, finish routine local steps without waiting for approval. You may make a focused local commit when the task is complete, checks pass, the staged diff contains only your work and the repository allows it. Leave ambiguous changes uncommitted. Report any commit and its checks.
  '' else ''
    Leave changes uncommitted unless the user requests a commit. Check the staged diff and include only the intended changes.
  '';
  shared = readFile ./common.md + ''

    ## Local scope

    ${commits}
    ${catalog.summary}
    The selected package list is in `~/.config/agents/environment.md`. Check it when choosing tools or diagnosing a missing command.
  '';
  delegation = ''

    ## Delegation

    When allowed, use an independent role for work that benefits from parallel investigation or a second check. Handle a small direct operation yourself. Give each worker a question, inputs, ownership boundary and acceptance check. Avoid overlapping edits. Review the results and resolve contradictions before reporting them. Scale concurrency to the independent work, available resources and client limits.
    ${if nativeDelegation then "Each specialist can delegate independent work when the client permits. Carry the original scope, constraints and effort through every level. Check for an existing worker before spawning another and integrate each result." else "Only worker may delegate further, to named leaves in one additional layer."}
    ${concatStringsSep "\n" (map (name: "- ${name} — ${roles.${name}.description}") names)}
  '';
  client = title: guidance: shared + delegation + ''

    ## ${title}

    ${guidance}
  '';
  instructions = {
    ".codex/AGENTS.md" = client "Codex" "Check the active approval policy and sandbox. Use the available role definitions and preserve the requested model and reasoning settings.";
    ".claude/CLAUDE.md" = client "Claude Code" "Use project instructions and the active permission mode. Check which tools the chosen subagent can actually use before assigning a task.";
    ".cursor/rules/working-agreement.mdc" = ''
      ---
      alwaysApply: true
      ---
    '' + client "Cursor" "Check the active workspace and the available agents. If a role is unavailable here, handle the task directly. Verify the target worktree before editing.";
    ".config/opencode/AGENTS.md" = client "OpenCode" "Respect the selected primary agent. Stay within planning scope in Plan mode. Inspect resolved permissions if a subagent cannot perform an expected operation.";
    ".pi/agent/AGENTS.md" = shared + delegation + ''

      ## Pi

      Check the active provider and loaded extensions before assuming a tool exists. Work directly unless a delegation extension is present and delegation is authorized. Keep the current session's model and authentication choices.
    '';
  };
  # OpenCode changed both the permission schema and the shell action in v2.
  openCodeRestrictions = if opencodeMajor == 1 then ''
    permission:
      edit: deny
      bash: deny
      task: deny
  '' else ''
    permissions:
      - action: edit
        resource: "*"
        effect: deny
      - action: shell
        resource: "*"
        effect: deny
  '';
  roleFiles = name:
    let
      role = roles.${name};
      limit = text: if role.inspect && !nativeDelegation then text else "";
      leaf = !nativeDelegation && name != "worker";
      prompt = role.prompt
        + (if role.inspect then " Inspect only. Do not modify files or run state-changing operations." else "")
        + (if nativeDelegation then " Delegate independent subtasks when useful and verify the combined result. Preserve the scope and permissions of your assignment."
           else if leaf then " You are a leaf. Do not delegate."
           else " Delegate to named specialists one level below you and keep their assignments separate.")
        + " Stay within the parent's assignment. Do not commit, activate changes or write to external services without explicit authorization.";
      header = ''
        ---
        name: ${name}
        description: ${toJSON role.description}
        model: inherit
      '';
      claudeLimits = if leaf then "disallowedTools: Agent\n" else "";
      claudeTools = "Read, Glob, Grep" + (if name == "researcher" then ", WebSearch, WebFetch" else "");
    in [
      (file ".codex/agents/${name}.toml" (''
        name = ${toJSON name}
        description = ${toJSON role.description}
        developer_instructions = ${toJSON prompt}
      '' + limit "sandbox_mode = \"read-only\"\n" + roleOptions name))
      (file ".claude/agents/${name}.md" (header + claudeLimits + limit "tools: ${claudeTools}\n" + "---\n\n${prompt}\n"))
      (file ".cursor/agents/${name}.md" (header + limit "readonly: true\n" + "---\n\n${prompt}\n"))
      (file ".config/opencode/agents/${name}.md" (''
        ---
        description: ${toJSON role.description}
        mode: subagent
      '' + limit openCodeRestrictions + "---\n\n${prompt}\n"))
    ];
  roleOptions = name:
    let
      opts = roleSettings.${name} or {};
      model = if opts ? model then "model = ${toJSON opts.model}\n" else "";
      effort = if opts ? effort then "model_reasoning_effort = ${toJSON opts.effort}\n" else "";
      disabled = if opts ? servers then builtins.filter (s: !(builtins.elem s opts.servers)) (attrNames servers) else [];
    in assert builtins.all (key: builtins.elem key [ "model" "effort" "servers" ]) (attrNames opts);
       assert !(opts ? model) || builtins.match "[A-Za-z0-9_./-]+" opts.model != null;
       assert !(opts ? effort) || builtins.elem opts.effort [ "low" "medium" "high" "xhigh" "max" ];
       assert !(opts ? servers) || builtins.all (s: builtins.hasAttr s servers) opts.servers;
       model + effort + (if nativeDelegation || name == "worker" then "" else "[agents]\nenabled = false\n")
       + concatStringsSep "" (map (s: "[mcp_servers.${toJSON s}]\nenabled = false\n") disabled);
in
assert builtins.isBool trusted;
assert builtins.isBool nativeDelegation && (!nativeDelegation || trusted);
assert builtins.all (name: builtins.hasAttr name roles) (attrNames roleSettings);
assert builtins.isString extraContext;
assert builtins.all (s: builtins.match "[a-zA-Z0-9_.+-]+" s != null) (capabilities ++ [ system acceleration ]);
assert builtins.elem opencodeMajor [ 1 2 ];
assert builtins.all (name: builtins.isString name && builtins.match "[a-zA-Z0-9_+.-]+" name != null) tools;
{
  inherit packages;
  skillSources = library.sources;
  files = instructions // desired // adapters.files // catalog.files // library.files
    // stopFiles
    // listToAttrs (concatMap roleFiles names);
}
