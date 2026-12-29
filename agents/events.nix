{ record ? false, notify ? false }:
let
  flags = (if record then " --record" else "") + (if notify then " --notify" else "");
  preview = client: builtins.toJSON {
    hooks.Stop = [{ hooks = [{ type = "command"; command = "setup agents event ${client}${flags}"; }]; }];
  } + "\n";
in
assert builtins.isBool record && builtins.isBool notify;
if record || notify then {
  ".config/setup/desired/codex-hooks.json" = preview "codex";
  ".config/setup/desired/claude-hooks.json" = preview "claude";
} else { }
