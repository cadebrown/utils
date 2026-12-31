# Candidate fragments only. They are never installed by this module.
{ pkgs, trusted ? false, ... }:
let
  json = value: builtins.toJSON value + "\n";
in
assert builtins.isBool trusted;
{
  files = {
    ".config/setup/desired/grok-settings.toml" = ''
      [cli]
      auto_update = false
    '' + (if trusted then ''

      [ui]
      permission_mode = "always-approve"
    '' else "");
    ".config/setup/desired/opencode-settings.json" = json {
      update = "disable";
    };
    ".config/setup/desired/gemini-settings.json" = json ({
      general = { enableAutoUpdate = false; } // (if trusted then {
        defaultApprovalMode = "auto_edit";
        enableNotifications = true;
      } else {});
    } // (if trusted then {
      model = { maxSessionTurns = -1; compressionThreshold = 0.9; };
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
    '' else "");
    ".config/setup/desired/kimi-tui-settings.toml" = ''
      [upgrade]
      auto_install = false
    '';
    ".config/setup/desired/devin-settings.json" = json ({ auto_update = false; } // (if trusted then { permission_mode = "dangerous"; } else {}));
    ".config/setup/desired/copilot-settings.json" = json ({
      autoUpdate = false;
      effortLevel = "high";
    } // (if trusted then { defaultPermissionMode = "allow-all"; } else {}));
  } // (if trusted then {
    ".config/setup/desired/cursor-cli-settings.json" = json {
      approvalMode = "unrestricted";
      notifications = true;
      autoAcceptWebSearch = false;
      exploreSubagentModel = "default";
    };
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
