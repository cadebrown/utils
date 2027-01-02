{ clients, roles, skills, servers, languages, plugins, tools, versions, system, acceleration, capabilities, prerequisites, python, extraContext }:
let
  inherit (builtins) attrNames mapAttrs concatStringsSep listToAttrs map;
  join = concatStringsSep ", ";
  # Package names can differ from their executable names. Only advertise
  # these starting points when the corresponding package was selected.
  commands = {
    gh = "GitHub gh";
    gwscli = "Workspace gwscli";
    google-cloud-sdk = "Google Cloud gcloud / bq";
    cf = "Cloudflare cf";
    wrangler = "Wrangler wrangler";
    cloudflared = "Tunnels cloudflared";
    "1password-cli" = "1Password op";
    huggingface-hub = "Hugging Face hf";
    memex = "History memex";
    qmd = "Local search qmd";
    ripgrep = "Code search rg";
    playwright-cli = "Browser tests playwright-cli";
    agent-chrome = "Shared agent Chrome agent-chrome";
  };
  selected = builtins.filter (name: builtins.elem name tools) (attrNames commands);
  lines = concatStringsSep "\n";
  items = set: lines (map (key: "- `${key}` — ${set.${key}}") (attrNames set));
  sections = {
    inherit skills plugins;
    clients = mapAttrs (_: c:
      "${c.scope} instructions · ${c.status} · ${c.guidance} · ${c.limitations}") clients;
    roles = mapAttrs (_: role: role.description) roles;
    servers = mapAttrs (_: s: (if s ? command then "local command" else "HTTPS or loopback endpoint")
      + (if s ? bearerTokenEnvVar || (s.envVars or []) != [] then " · requires a runtime environment reference" else "")
      + (if s ? cliAuth then " · Claude Code, Codex and Grok reuse the ${s.cliAuth} sign-in" else "")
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
    ${if selected == [] then "" else "Selected CLI routes to verify here — " + join (map (name: commands.${name}) selected) + "."}
    ${if skills ? tool-routing then "Use the tool-routing skill to compare CLI coverage with connector-only features. Run setup agents skills to locate installed skill files." else ""}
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
