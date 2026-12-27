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
    inherit pkgs acceleration trusted preferences servers;
    inherit tools;
  } // options.${name} or {});
  parts = lib.genAttrs enable (part inventory.tools);
  chosen = builtins.attrValues parts;
  packages = lib.unique (
    [ (import ./cli.nix { inherit pkgs; }) pkgs.just pkgs.rtk ]
    ++ extraPackages ++ lib.concatMap (name: (part [] name).packages) enable
  );
  inventory = {
    inherit host revision;
    capabilities = builtins.attrNames parts;
    tools = lib.sort builtins.lessThan (lib.unique (map lib.getName packages));
    versions = builtins.listToAttrs (map (p: {
      name = lib.getName p;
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
      label = lib.getName p;
      version = lib.getVersion p;
    in "- `${label}`" + lib.optionalString (version != "") " · ${version}"
      + lib.optionalString (builtins.isString url && lib.hasPrefix "https://" url) " · <${url}>";
  files = lib.foldl' add {
    ".config/agents/references.md" = ''
      # Package references

      These are upstream references from the pinned package metadata.
      Check local help and manual pages for the selected release. Use the Nix expression
      for an exact source revision. Entries without an upstream link are still selectable.

      ${lib.concatMapStringsSep "\n" reference packages}
    '';
    ".config/setup/inventory.json" = builtins.toJSON inventory;
  } (map (p: p.files) chosen);
in
assert lib.assertMsg (lib.all (k: builtins.hasAttr k modules) (builtins.attrNames options ++ enable))
  "Unknown capability in profile";
{
  inherit packages inventory files;
  darwinDefaults = parts.desktop.darwinDefaults or {};
}
