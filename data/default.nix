{
  pkgs,
  skillRoots ? [ ".agents" ],
  withSurrealDB ? false,
  ...
}:
let
  skills = import ../nix/skills.nix {
    roots = skillRoots;
    entries.query-local-data."SKILL.md" = builtins.readFile ./query-local-data/SKILL.md;
  };
in {
  packages = with pkgs; [
    sqlite
    sqlite-utils
    litecli
    postgresql
    pgcli
    pgformatter
    duckdb
    usql
    valkey
    miller
    xan
    visidata
  ] ++ lib.optional withSurrealDB surrealdb;

  inherit (skills) files;
  skillDescriptions = skills.descriptions;
}
