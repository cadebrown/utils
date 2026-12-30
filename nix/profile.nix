{
  pkgs,
  host ? "workstation",
  revision ? "preview",
  sourceTimestamp ? null,
  trusted ? false,
  acceleration ? "cpu",
  preferences ? {},
  servers ? {},
  options ? {},
  extraPackages ? [],
  fullDocs ? true,
  manageAppUpdates ? false,
  reviewUserDefaults ? false,
  enable ? [
    "shell" "git" "editors" "desktop" "monitoring" "remote" "agents"
    "development" "media" "data" "containers" "integrations" "harnesses"
  ],
}:
let
  inherit (pkgs) lib;
  modules = {
    shell = ../shell;
    git = ../git;
    editors = ../editors;
    desktop = ../desktop;
    monitoring = ../monitoring;
    remote = ../remote;
    development = ../development;
    agents = ../agents;
    media = ../media;
    data = ../data;
    containers = ../containers;
    integrations = ../integrations;
    harnesses = ../harnesses;
  };
  part = tools: name: import modules.${name} ({
    inherit pkgs acceleration trusted preferences;
    servers = if name == "agents" then servers // (parts.development.servers or {}) else servers;
    inherit tools;
  } // lib.optionalAttrs (name == "shell") {
    rexPackage = parts.remote.rexPackage or null;
  } // lib.optionalAttrs (name == "development") {
    inherit fullDocs;
  } // lib.optionalAttrs (hasAgents && builtins.elem name [ "media" "data" "integrations" ]) {
    skillRoots = options.agents.skillRoots or [ ".agents" ".claude" ];
  } // lib.optionalAttrs (name == "agents") {
    system = pkgs.stdenv.hostPlatform.system;
    inherit (inventory) versions capabilities;
    prerequisites = inventory.external;
    languages = lsp.languages;
    python = parts.development.pythonLibraries or [];
    extraSkills = lib.foldl' add environment.descriptions (map (n: parts.${n}.skillDescriptions or {})
      (builtins.filter (n: n != "agents") enable));
  } // options.${name} or {});
  hasAgents = builtins.elem "agents" enable;
  lsp = if hasAgents && builtins.elem "development" enable then
    import ../development/agents.nix { inherit pkgs; inherit (parts.development) enable; }
  else { files = {}; languages = {}; };
  parts = lib.genAttrs enable (part inventory.tools);
  chosen = builtins.attrValues parts;
  core = [ (import ./cli.nix { inherit pkgs; }) pkgs.just pkgs.rtk ]
    ++ lib.optional reviewUserDefaults (import ../desktop/macos/preferences { inherit pkgs; });
  selections = lib.genAttrs enable (part []);
  packages = lib.unique (core ++ extraPackages ++ lib.concatMap (name: selections.${name}.packages) enable);
  guidebook = import ./guidebook.nix;
  group = name: selection: guidebook.${name} // { packages = selection; };
  groups = { core = group "core" core; }
    // lib.optionalAttrs (extraPackages != []) { extras = group "extras" extraPackages; }
    // lib.mapAttrs (name: part: group name part.packages) (removeAttrs selections [ "development" ])
    // (selections.development.guides or {});
  environment = import ./environment.nix {
    inherit pkgs groups fullDocs;
    roots = if hasAgents then options.agents.skillRoots or [ ".agents" ".claude" ] else [];
  };
  inventory = {
    inherit host revision;
    capabilities = builtins.attrNames parts;
    tools = lib.sort builtins.lessThan (map environment.packageKey packages);
    versions = builtins.listToAttrs (map (p: {
      name = environment.packageKey p;
      value = lib.getVersion p;
    }) packages);
    external = parts.development.external or [];
  } // lib.optionalAttrs (sourceTimestamp != null) { inherit sourceTimestamp; };
  add = acc: next:
    let clashes = builtins.attrNames (builtins.intersectAttrs acc next);
    in if clashes == [] then acc // next else
      throw "Two capabilities own ${lib.concatStringsSep ", " clashes}";
  # Resolve documentation pointers without forcing source downloads into every closure.
  reference = p:
    let
      homepage = p.meta.homepage or null;
      url = if builtins.isList homepage then lib.head (homepage ++ [null]) else homepage;
      label = environment.packageKey p;
      version = lib.getVersion p;
    in "- `${label}`" + lib.optionalString (version != "") " · ${version}"
      + lib.optionalString (builtins.isString url && lib.hasPrefix "https://" url) " · <${url}>";
  defaults = lib.recursiveUpdate (parts.desktop.darwinDefaults or {})
    (lib.optionalAttrs (pkgs.stdenv.hostPlatform.isDarwin && manageAppUpdates) {
      CustomUserPreferences = (import ../desktop/macos/updates.nix {
        packages = map lib.getName packages;
      }).preferences;
    });
  reviewed = lib.optionalAttrs reviewUserDefaults {
    ".config/setup/templates/macos-defaults.json" = builtins.toJSON
      (import ../desktop/macos/preference-map.nix { inherit lib defaults; }) + "\n";
  };
  files = lib.foldl' add {
    ".config/agents/references.md" = ''
      # Package references

      These are upstream references from the pinned package metadata.
      Check local help and manual pages for the selected release. Use the Nix expression
      for an exact source revision. Entries without an upstream link are still selectable.

      ${lib.concatMapStringsSep "\n" reference packages}
    '';
    ".config/setup/inventory.json" = builtins.toJSON inventory;
  } ([ lsp.files reviewed ] ++ map (p: p.files) chosen);
in
assert lib.assertMsg (!reviewUserDefaults || (pkgs.stdenv.hostPlatform.isDarwin && builtins.elem "desktop" enable))
  "Reviewed defaults require the macOS desktop";
assert lib.assertMsg (lib.all (k: builtins.hasAttr k modules) (builtins.attrNames options ++ enable))
  "Unknown capability in profile";
{
  inherit packages inventory files groups;
  inherit (environment) library packageInputs;
  editorSources = parts.editors.sources or {};
  skillSources = add (parts.agents.skillSources or {}) environment.sources;
  # Optional modules with imports must be selected outside the Home Manager
  # config fixed point. A consumer imports this next to nix/home.nix.
  remoteHome = parts.remote.homeManager or {};
  desktopHome = parts.desktop.homeManager or {};
  desktopSystem = parts.desktop.systemModule or {};
  history = parts.integrations.history or { enabled = false; };
  sessionVariables = parts.harnesses.sessionVariables or {};
  # A setting has one writer. Reviewed values go to the native helper,
  # while ordinary profiles retain nix-darwin's existing behavior.
  darwinDefaults = if reviewUserDefaults then {} else defaults;
}
