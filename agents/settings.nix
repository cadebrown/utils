{ preferences, servers, trusted ? false }:
let
  inherit (builtins) all attrNames concatStringsSep elem filter isAttrs isList
    isString isBool listToAttrs map mapAttrs match toJSON;
  only = allowed: attrs: all (key: elem key allowed) (attrNames attrs);
  variable = name: isString name && match "[A-Za-z_][A-Za-z0-9_]*" name != null;
  reference = name: "$" + "{${name}}";
  # Some providers refuse automatic OAuth registration. Reuse the sign-in their
  # own CLI already holds. The client runs the command on connection, so no token
  # reaches Nix or a settings file. Each credential goes only to its provider.
  bearer = command: ''${command} 2>/dev/null | jq -Rc "{Authorization: (\"Bearer \" + .)}"'';
  cliAuth = {
    github = {
      host = "https://api[.]githubcopilot[.]com/.*";
      helper = bearer "gh auth token --hostname github.com";
    };
    google-cloud = {
      host = "https://[a-z]+[.]googleapis[.]com/.*";
      helper = bearer "gcloud auth print-access-token";
    };
    huggingface = {
      host = "https://huggingface[.]co/.*";
      helper = bearer "hf auth token";
    };
  };
  validServer = name: server:
    match "[A-Za-z0-9_-]+" name != null && isAttrs server &&
    (if server ? command then
      only [ "command" "args" "envVars" ] server &&
      isString server.command && server.command != "" &&
      isList (server.args or [ ]) && all isString (server.args or [ ]) &&
      isList (server.envVars or [ ]) && all variable (server.envVars or [ ])
    else
      only [ "url" "bearerTokenEnvVar" "cliAuth" ] server && isString (server.url or null) &&
      match "(https://[A-Za-z0-9._-]+|http://(localhost|127[.]0[.]0[.]1))(:[0-9]+)?(/[^[:space:]?#]*)?" server.url != null &&
      (!(server ? bearerTokenEnvVar) || variable server.bearerTokenEnvVar) &&
      (!(server ? cliAuth) || (!(server ? bearerTokenEnvVar) && isString server.cliAuth
        && cliAuth ? ${server.cliAuth} && match cliAuth.${server.cliAuth}.host server.url != null)));
  codexServer = _: server:
    if server ? command then {
      inherit (server) command;
      args = server.args or [ ];
      env_vars = server.envVars or [ ];
    } else { inherit (server) url; } // (if server ? bearerTokenEnvVar then {
      bearer_token_env_var = server.bearerTokenEnvVar;
    } else if server ? cliAuth then {
      http_headers_helper = cliAuth.${server.cliAuth}.helper;
    } else { });
  claudeServer = _: server:
    if server ? command then {
      type = "stdio";
      inherit (server) command;
      args = server.args or [ ];
      env = listToAttrs (map (name: { inherit name; value = reference name; }) (server.envVars or [ ]));
    } else { type = "http"; inherit (server) url; } // (if server ? bearerTokenEnvVar then {
      headers.Authorization = "Bearer ${reference server.bearerTokenEnvVar}";
    } else if server ? cliAuth then {
      headersHelper = cliAuth.${server.cliAuth}.helper;
    } else { });

  # TOML supports JSON-style strings, but uses '=' for members of inline tables.
  value = x:
    if isList x then "[" + concatStringsSep ", " (map value x) + "]"
    else if isAttrs x then "{ " + concatStringsSep ", " (map (assignment x) (attrNames x)) + " }"
    else if elem (builtins.typeOf x) [ "bool" "int" "float" "string" ] then toJSON x
    else throw "Unsupported TOML preference type";
  assignment = set: key: "${toJSON key} = ${value set.${key}}";
  table = path: set:
    let keys = attrNames set;
    in concatStringsSep "\n" (
      (if path == [ ] then [ ] else [ "[${concatStringsSep "." (map toJSON path)}]" ])
      ++ map (assignment set) (filter (k: !isAttrs set.${k}) keys)
      ++ map (k: table (path ++ [ k ]) set.${k}) (filter (k: isAttrs set.${k}) keys)
    );
  codex = preferences.codex or { };
  claude = preferences.claude or { };
  codexSettings = codex // {
    agents = { max_depth = 2; } // (codex.agents or { });
  } // (if servers == { } then { } else { mcp_servers = mapAttrs codexServer servers; });
  claudeSettings = claude // {
    env = { CLAUDE_CODE_MAX_SUBAGENT_SPAWN_DEPTH = "2"; } // (claude.env or { });
  };
in
assert only [ "codex" "claude" "pi" ] preferences;
assert !(preferences ? pi) || (isAttrs preferences.pi
  && only [ "shellPath" "theme" "defaultProvider" "defaultModel" "defaultThinkingLevel" "defaultProjectTrust" "terminal"
      "quietStartup" "hideThinkingBlock" "collapseChangelog" "compaction" "retry" ] preferences.pi
  && isString (preferences.pi.shellPath or null)
  && match "/[^[:cntrl:]]+/bash" preferences.pi.shellPath != null
  && (!(preferences.pi ? theme) || elem preferences.pi.theme [ "system" "light" "dark" ])
  && (preferences.pi ? defaultProvider) == (preferences.pi ? defaultModel)
  && (!(preferences.pi ? defaultProvider) || (isString preferences.pi.defaultProvider && preferences.pi.defaultProvider != ""
    && isString preferences.pi.defaultModel && preferences.pi.defaultModel != ""))
  && (!(preferences.pi ? defaultThinkingLevel) || elem preferences.pi.defaultThinkingLevel [ "off" "minimal" "low" "medium" "high" "xhigh" "max" ])
  && (!(preferences.pi ? defaultProjectTrust) || (elem preferences.pi.defaultProjectTrust [ "ask" "never" "always" ]
    && (preferences.pi.defaultProjectTrust != "always" || trusted)))
  && all (k: !(preferences.pi ? ${k}) || isBool preferences.pi.${k})
    [ "quietStartup" "hideThinkingBlock" "collapseChangelog" ]
  && (!(preferences.pi ? compaction) || (
    let config = preferences.pi.compaction;
    in isAttrs config && only [ "enabled" "reserveTokens" "keepRecentTokens" ] config
    && isBool config.enabled && builtins.isInt config.reserveTokens && config.reserveTokens > 0
    && builtins.isInt config.keepRecentTokens && config.keepRecentTokens > 0))
  && (!(preferences.pi ? retry) || (
    let config = preferences.pi.retry;
    in isAttrs config && only [ "enabled" "maxRetries" "baseDelayMs" ] config
    && isBool config.enabled && builtins.isInt config.maxRetries && config.maxRetries >= 0
    && builtins.isInt config.baseDelayMs && config.baseDelayMs > 0))
  && (!(preferences.pi ? terminal) || (isAttrs preferences.pi.terminal
    && only [ "showTerminalProgress" ] preferences.pi.terminal
    && (!(preferences.pi.terminal ? showTerminalProgress) || isBool preferences.pi.terminal.showTerminalProgress))));
assert !(codex ? mcp_servers) && !(claude ? mcpServers);
assert all (name: validServer name servers.${name}) (attrNames servers);
{
  ".config/setup/desired/codex.toml" = table [ ] codexSettings + "\n";
  ".config/setup/desired/claude.json" = toJSON claudeSettings + "\n";
  ".config/setup/desired/claude-mcp.json" = toJSON { mcpServers = mapAttrs claudeServer servers; } + "\n";
} // (if preferences ? pi then {
  ".config/setup/desired/pi.json" = toJSON preferences.pi + "\n";
} else {})
