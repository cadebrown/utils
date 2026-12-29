# Discover only this checkout's authored skills. Never traverse the user's home.
{ roots, excluded ? [], upstream ? { catalog = {}; sources = {}; }, extras ? {} }:
let
  inherit (builtins) attrNames mapAttrs map filter concatMap listToAttrs elem;
  directories = builtins.readDir ./skills;
  local = filter (name: directories.${name} == "directory") (attrNames directories);
  enabled = filter (name: !(elem name excluded)) local;
  pair = name: value: { inherit name value; };
  original = import ../nix/skills.nix {
    inherit roots;
    entries = listToAttrs (map (name: pair name {
      "SKILL.md" = builtins.readFile (./skills + "/${name}/SKILL.md");
    }) enabled);
  };
  external = mapAttrs (name: _: upstream.catalog.${name}.description) upstream.sources;
  names = enabled ++ attrNames external ++ attrNames extras;
  unique = items: builtins.length (attrNames (listToAttrs (map (n: pair n true) items))) == builtins.length items;
in
assert builtins.all (name: elem name local) excluded;
assert unique roots && unique names;
{
  entries = original.descriptions // extras // external;
  inherit (original) files;
  sources = listToAttrs (concatMap (name: map (root: pair "${root}/skills/${name}" upstream.sources.${name}) roots) (attrNames external));
}
