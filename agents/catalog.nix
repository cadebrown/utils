{ clients, roles, skills, servers, languages, plugins, tools, versions, system, acceleration, capabilities, prerequisites, python, extraContext }:
let
  inherit (builtins) attrNames mapAttrs concatStringsSep listToAttrs map;
  join = concatStringsSep ", ";
  lines = concatStringsSep "\n";
  items = set: lines (map (key: "- `${key}` — ${set.${key}}") (attrNames set));
  sections = {
    inherit skills plugins;
    clients = mapAttrs (_: c:
      "${c.scope} instructions · ${c.status} · ${c.guidance} · ${c.limitations}") clients;
    roles = mapAttrs (_: role: role.description) roles;
    servers = mapAttrs (_: s: (if s ? command then "local command" else "HTTPS or loopback endpoint")
      + (if s ? bearerTokenEnvVar || (s.envVars or []) != [] then " · requires a runtime environment reference" else "")
      + " · verify availability in the current client") servers;
    languages = mapAttrs (_: v: builtins.baseNameOf v.command + " · " +
      join (attrNames v.extensionToLanguage)) languages;
    tools = listToAttrs (map (name: {
      inherit name;
      value = let version = versions.${name} or ""; in
        if version == "" then "profile selection" else "version ${version}";
    }) tools);
  };
  summary = ''
    ## Environment at a glance

    Target ${system}, acceleration ${acceleration}. ${if capabilities == [] then "No capability list supplied." else "Selected groups include " + join capabilities + "."}
    ${if tools == [] then "Confirm tool availability first." else ''
      The profile selects ${toString (builtins.length tools)} packages. Use setup tools --groups for the task map, setup tools --commands TERM for executable names and setup tools --docs TERM for local guides and manuals. Check the active PATH and any project override before use.
    ''}
    ${if languages == {} then "" else "Language servers available for configuration include " + join (attrNames languages) + "."}
    ${if servers == {} then "" else "Configured server candidates include " + join (attrNames servers) + "."}
    Use setup agents list skills --find TERM for workflow discovery and setup agents doctor for local client evidence. A selected package or integration may still need installation, permissions, sign-in or a running service.
    ${extraContext}
  '';
in {
  inherit summary;
  files = {
    ".config/agents/catalog.json" = builtins.toJSON { schemaVersion = 1; inherit sections; } + "\n";
    ".config/agents/environment.md" = ''
      # Declared tools

      ${summary}
      ## Prerequisites

      ${if prerequisites == [] then "No additional prerequisites declared." else lines (map (s: "- " + s) prerequisites)}

      ## Python environment

      ${if python == [] then "No Python libraries declared." else join python}

      ## Language servers

      ${items sections.languages}

      ## Shared skills

      ${items sections.skills}

      ## Client integrations

      ${items sections.clients}

      ## MCP

      ${items sections.servers}

      ## Plugins and optional integrations

      ${items sections.plugins}

      ## Packages

      ${items sections.tools}
    '';
  };
}
