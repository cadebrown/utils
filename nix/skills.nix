# Route each capability's complete authored skill to the selected client roots.
{ roots, entries }:
let
  inherit (builtins) attrNames concatMap listToAttrs map mapAttrs;
  content = name: files:
    let
      match = builtins.match "---\nname: ([a-z0-9-]+)\ndescription: ([^\n]+)\n---\n.*" files."SKILL.md";
    in assert match != null && builtins.head match == name;
      builtins.elemAt match 1;
  file = root: name: path: {
    name = "${root}/skills/${name}/${path}";
    value = entries.${name}.${path};
  };
in
assert roots != [] && builtins.all (root: builtins.elem root [
  ".agents" ".claude" ".cursor" ".gemini" ".pi/agent" ".config/opencode" ".copilot"
]) roots;
{
  descriptions = mapAttrs content entries;
  files = listToAttrs (concatMap (name:
    concatMap (root: map (file root name) (attrNames entries.${name})) roots
  ) (attrNames entries));
}
