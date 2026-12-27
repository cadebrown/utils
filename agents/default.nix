{
  pkgs,
  trusted ? false,
  tools ? [ ],
  preferences ? { },
  servers ? { },
  packageNames ? [ "codex" "opencode" "pi-coding-agent" ],
  opencodeMajor ? 2,
  ...
}:
let
  inherit (builtins) attrNames concatMap concatStringsSep listToAttrs map readFile toJSON;
  roles = import ./roles.nix;
  desired = import ./settings.nix { inherit preferences servers; };
  names = attrNames roles;
  skillNames = [ "deslop" "tldr" "handoff" "environment" "lean" "git-workflow" "native-debug" "mlir" "second-opinion" "source-review" "pull-request" ];
  file = name: value: { inherit name value; };
  packages = map (name: pkgs.${name}) packageNames;
  inventory = attrNames (listToAttrs (map (name: file name true) tools));
  environment = ''
    # Declared tools

    This list comes from the selected package profile. Verify the executable, version and path in the current session before relying on a tool. A package can expose several commands or none.

    ${if inventory == [ ] then "No package inventory supplied." else concatStringsSep "\n" (map (name: "- `${name}`") inventory)}
  '';
  commits = if trusted then ''
    For authorized implementation work, finish routine local steps without waiting for approval. You may make a focused local commit when the task is complete, checks pass, the staged diff contains only your work and the repository allows it. Leave ambiguous changes uncommitted. Report any commit and its checks.
  '' else ''
    Leave changes uncommitted unless the user requests a commit. Check the staged diff and include only the intended changes.
  '';
  shared = readFile ./common.md + ''

    ## Local scope

    ${commits}
    The selected package list is in `~/.config/agents/environment.md`. Check it when choosing tools or diagnosing a missing command.
  '';
  delegation = ''

    ## Delegation

    When allowed, use an independent role for work that benefits from parallel investigation or a second check. Handle a small direct operation yourself. Give each worker a question, inputs, ownership boundary and acceptance check. Avoid overlapping edits. Review the results and resolve contradictions before reporting them. Only worker may delegate further, to at most two leaf roles in one additional layer. Respect any tighter client limit.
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
    ".pi/agent/AGENTS.md" = shared + ''

      ## Pi

      Check the active provider and loaded extensions before assuming a tool exists. Work directly unless a delegation extension is present and delegation is authorized. Keep the current session's model and authentication choices.
    '';
    ".config/agents/environment.md" = environment;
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
      limit = text: if role.inspect then text else "";
      prompt = role.prompt + limit " Inspect only. Do not modify files or run state-changing operations."
        + (if name == "worker" then "" else " You are a leaf. Do not delegate.")
        + " Stay within the parent's assignment. Do not commit, activate changes or write to external services.";
      header = ''
        ---
        name: ${name}
        description: ${toJSON role.description}
        model: inherit
      '';
      claudeLimits = if name == "worker" then "" else "disallowedTools: Agent\n";
      claudeTools = "Read, Glob, Grep" + (if name == "researcher" then ", WebSearch, WebFetch" else "");
    in [
      (file ".codex/agents/${name}.toml" (''
        name = ${toJSON name}
        description = ${toJSON role.description}
        developer_instructions = ${toJSON prompt}
      '' + limit "sandbox_mode = \"read-only\"\n"))
      (file ".claude/agents/${name}.md" (header + claudeLimits + limit "tools: ${claudeTools}\n" + "---\n\n${prompt}\n"))
      (file ".cursor/agents/${name}.md" (header + limit "readonly: true\n" + "---\n\n${prompt}\n"))
      (file ".config/opencode/agents/${name}.md" (''
        ---
        description: ${toJSON role.description}
        mode: subagent
      '' + limit openCodeRestrictions + "---\n\n${prompt}\n"))
    ];
  skillFiles = name: map (base:
    file "${base}/skills/${name}/SKILL.md" (readFile (./skills + "/${name}/SKILL.md"))
  ) [ ".agents" ".claude" ];
in
assert builtins.isBool trusted;
assert builtins.elem opencodeMajor [ 1 2 ];
assert builtins.all (name: builtins.isString name && builtins.match "[a-zA-Z0-9_+.-]+" name != null) tools;
{
  inherit packages;
  files = instructions // desired // listToAttrs (concatMap roleFiles names ++ concatMap skillFiles skillNames);
}
