# Public directory of integration choices. Nothing is connected by importing it.
{ pkgs, enable ? [] }:
let
  inherit (pkgs) lib;
  inherit (import ./cli-auth.nix) servers;
  local = {
    nixos = { package = import ./mcp-nixos { inherit pkgs; }; };
    lean-lsp = { package = pkgs.lean-lsp-mcp; };
    playwright = { package = pkgs.playwright-mcp; args = [ "--headless" "--isolated" ]; };
  };
  selected = lib.unique enable;
  server = name:
    if servers ? ${name} then servers.${name}
    else { command = local.${name}.package.meta.mainProgram; args = local.${name}.args or []; };
in
assert lib.all (name: servers ? ${name} || local ? ${name}) selected;
{
  servers = lib.genAttrs selected server;
  packages = map (name: local.${name}.package) (builtins.filter (n: local ? ${n}) selected);
}
