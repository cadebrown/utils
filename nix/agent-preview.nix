# A review tree contains only generated declarations. Keep the expected home
# hierarchy so the same CLI can inspect a candidate without installing it.
{ lib, files }:
let
  prefix = ".config/setup/desired/";
  selected = lib.filterAttrs (name: _: lib.hasPrefix prefix name) files;
in {
  ".config" = {
    agents = {
      "clients.json" = files.".config/agents/clients.json";
      "catalog.json" = files.".config/agents/catalog.json";
    } // lib.optionalAttrs (files ? ".config/agents/plugin-policy.json") {
      "plugin-policy.json" = files.".config/agents/plugin-policy.json";
    };
    setup.desired = lib.mapAttrs' (name: value:
      lib.nameValuePair (lib.removePrefix prefix name) value) selected;
  };
}
