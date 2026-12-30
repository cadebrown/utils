# Build exactly the reviewed extension set. Code can scan the immutable index
# directly, with no Marketplace request from a login or activation script.
{ pkgs, entries }:
let
  inherit (pkgs) lib;
  extra = import ./extra-extensions.nix { inherit pkgs; };
  resolve = row:
    let
      id = lib.toLower row.id;
      parts = lib.splitString "." id;
      extension = extra.${id} or (lib.attrByPath parts null pkgs.vscode-extensions);
    in
    assert lib.assertMsg (extension != null)
      "No pinned VS Code extension for ${id}. Add a fixed release or exclude the ID explicitly.";
    assert lib.assertMsg (lib.toLower extension.vscodeExtUniqueId == id)
      "The packaged VS Code extension does not match ${id}.";
    extension;
  packages = map resolve entries;
  manifest = lib.zipListsWith (entry: package: entry // { nixVersion = package.version; }) entries packages;
  index = pkgs.writeTextFile {
    name = "workstation-code-index";
    destination = "/share/vscode/extensions/extensions.json";
    text = pkgs.vscode-utils.toExtensionJson packages;
  };
  combined = pkgs.buildEnv {
    name = "workstation-code-extensions";
    paths = packages ++ [ index ];
    ignoreCollisions = false;
    pathsToLink = [ "/share/vscode/extensions" ];
    nativeBuildInputs = [ pkgs.jq ];
    postBuild = ''
      root="$out/share/vscode/extensions"
      jq -e 'length == ${toString (builtins.length entries)}' "$root/extensions.json" >/dev/null
      while IFS=$'\t' read -r id version folder; do
        test -d "$root/$id"
        test "$root/$id" -ef "$folder"
        jq -e --arg id "$id" --arg version "$version" '
          ((.publisher + "." + .name | ascii_downcase) == ($id | ascii_downcase))
          and .version == $version' "$folder/package.json" >/dev/null
      done < <(jq -r '.[] | [.identifier.id, .version, .location.path] | @tsv' "$root/extensions.json")
    '';
  };
in
assert builtins.length entries == builtins.length (lib.unique (map (entry: lib.toLower entry.id) entries));
{
  inherit manifest;
  directory = "${combined}/share/vscode/extensions";
  inherit combined;
}
