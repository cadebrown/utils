# Only explicitly chosen providers. Keep web imports, sync and browser listeners off.
{ sources ? [], excludePaths ? [], redact ? true, sourceHomes ? {} }:
let
  supported = [ "claude" "codex" "cursor" "opencode" "pi" "copilot" "grok" "antigravity" "kimi" ];
  inherit (builtins) all attrNames concatMap elem isList isString length listToAttrs map toJSON;
  unique = list: length (attrNames (listToAttrs (map (name: { inherit name; value = true; }) list))) == length list;
  enabled = sources != [];
  locations = [ "CLAUDE_CONFIG_DIR" "CODEX_HOME" "COPILOT_HOME" "GROK_HOME"
    "KIMI_CODE_HOME" "PI_CODING_AGENT_DIR" "PI_CODING_AGENT_SESSION_DIR"
    "OPENCODE_DATA_DIR" "ANTIGRAVITY_HOME" "CURSOR_DATA_DIR" "XDG_DATA_HOME" ];
  validLocation = key: elem key locations && isString sourceHomes.${key}
    && builtins.match "/[^[:cntrl:]]+" sourceHomes.${key} != null;
in
assert builtins.isBool redact;
assert builtins.isAttrs sourceHomes && all validLocation (attrNames sourceHomes);
assert isList sources && all (name: elem name supported) sources && unique sources;
assert isList excludePaths && all (s: isString s && s != "" && builtins.match "[^[:cntrl:]]+" s != null) excludePaths;
{
  inherit enabled sources;
  environment = map (name: "${name}=${sourceHomes.${name}}") (attrNames sourceHomes);
  config = (if enabled then ''
    index_service_mode = "continuous"
    index_service_watch_mode = "events"
    index_service_resync_interval = 900
    index_service_web_ui = false
    index_service_mcp = false
  '' else "") + "exclude_paths = ${toJSON excludePaths}\n" + builtins.replaceStrings
    [ "enabled = true" ] [ "enabled = ${toJSON redact}" ] (builtins.readFile ./memex.toml);
  args = if !enabled then [] else [
    "daemon" "run" "--non-interactive" "--no-update-check" "--no-mcp"
    "--watch-mode" "events" "--no-embeddings"
  ] ++ concatMap (name: [ "--only-source" name ]) sources;
}
