{
  pkgs,
  withSurrealDB ? false,
  ...
}:
{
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

  files.".agents/skills/query-local-data/SKILL.md" = builtins.readFile ./query-local-data/SKILL.md;
}
