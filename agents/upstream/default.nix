{ pkgs, enable ? [ ] }:
let
  catalog = import ./catalog.nix;
  source = name:
    let
      pin = catalog.${name};
      archive = pkgs.fetchzip {
        name = "source";
        url = "${pin.origin}/archive/${pin.revision}.tar.gz";
        inherit (pin) hash;
      };
    in {
      inherit name;
      value = if pin.directory == "." then "${archive}" else "${archive}/${pin.directory}";
    };
in
assert builtins.isList enable;
assert builtins.all (name: builtins.isString name && builtins.hasAttr name catalog) enable;
{
  inherit catalog;
  sources = builtins.listToAttrs (map source enable);
}
