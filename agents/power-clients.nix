# Candidate fragments only. They are never installed by this module.
{ pkgs, trusted ? false, opencodeModel ? "opencode-go/kimi-k3.2-flash", opencodeEffort ? null, copilotEffort ? "high", ... }:
let
  json = value: builtins.toJSON value + "\n";
  defaultOpenCodeModel = "opencode-go/kimi-k3.2-flash";
  # Name the effort on build and compaction agents because the root model drops
  # its variant. Only the default model implies "max"; a consumer-chosen model
  # without an explicit effort uses that model's own default variant.
  effort = if opencodeEffort != null then opencodeEffort
    else if opencodeModel == defaultOpenCodeModel then "max" else null;
  openCodeModel = if effort == null then opencodeModel else "${opencodeModel}#${effort}";
  # OpenCode only honours artifact_publish for an explicit allow rule.
  allowAll = [
    { action = "*"; resource = "*"; effect = "allow"; }
    { action = "artifact_publish"; resource = "*"; effect = "allow"; }
  ];
in
assert builtins.isBool trusted;
assert builtins.isString opencodeModel
  && builtins.match "[A-Za-z0-9._:@/-]+/[A-Za-z0-9._:@/-]+" opencodeModel != null;
assert effort == null || builtins.elem effort [ "none" "minimal" "low" "medium" "high" "xhigh" "max" ];
assert builtins.elem copilotEffort [ "none" "minimal" "low" "medium" "high" "xhigh" "max" ];
{
  files = {
    ".config/setup/desired/grok-settings.toml" = ''
      [cli]
      auto_update = false
    '' + (if trusted then ''

      [ui]
      permission_mode = "always-approve"
    '' else "");
    ".config/setup/desired/opencode-settings.json" = json ({
      update = "disable";
    } // (if trusted then {
      share = "disabled";
      model = opencodeModel;
      default_agent = "build";
      # Allow deep nested delegation instead of OpenCode's default depth of 2.
      experimental = { subagent_depth = 16; };
      # Keep the catalog's full context windows instead of billing defaults.
      plugins = [
        "-opencode.provider.claude-context-caps"
        "-opencode.provider.openai-context-caps"
      ];
      permissions = allowAll;
      # Compact as late as the window allows; keep a generous recent tail.
      compaction = {
        auto = true;
        background = true;
        buffer = "1%";
        keep = { tokens = 50000; };
      };
      agents = {
        build = { model = openCodeModel; permissions = allowAll; };
        compaction = { model = openCodeModel; };
      };
    } else {}));
    ".config/setup/desired/gemini-settings.json" = json ({
      general = { enableAutoUpdate = false; } // (if trusted then {
        defaultApprovalMode = "auto_edit";
        enableNotifications = true;
      } else {});
    } // (if trusted then {
      model = { maxSessionTurns = -1; compressionThreshold = 0.99; };
      tools.shell.inactivityTimeout = 900;
      security.folderTrust.enabled = true;
    } else {}));
    ".config/setup/desired/kimi-settings.toml" = (if trusted then ''
      default_permission_mode = "auto"
    '' else "") + ''
      telemetry = false

      [thinking]
      enabled = true
      effort = "high"
    '' + (if trusted then ''

      [task]
      bash_task_timeout_s = 0

      [subagent]
      timeout_ms = 0

      [swarm]
      timeout_ms = 0

      [loop_control]
      compaction_trigger_ratio = 0.99
      reserved_context_size = 16384
    '' else "");
    ".config/setup/desired/kimi-tui-settings.toml" = ''
      [upgrade]
      auto_install = false
    '';
    ".config/setup/desired/devin-settings.json" = json ({ auto_update = false; } // (if trusted then { permission_mode = "dangerous"; } else {}));
    ".config/setup/desired/copilot-settings.json" = json ({
      autoUpdate = false;
      effortLevel = copilotEffort;
    } // (if trusted then { defaultPermissionMode = "allow-all"; } else {}));
  } // (if trusted then {
    ".config/setup/desired/antigravity-cli-settings.json" = json {
      toolPermission = "always-proceed";
      notifications = true;
    };
  } else {});
  sessionVariables = {
    AGY_CLI_DISABLE_AUTO_UPDATE = "true";
    COPILOT_AUTO_UPDATE = "false";
    OPENCODE_DISABLE_AUTOUPDATE = "true";
    GEMINI_CLI_DISABLE_AUTO_UPDATE = "1";
    DISABLE_AUTOUPDATER = "1";
    PI_OFFLINE = "1";
  };
}
