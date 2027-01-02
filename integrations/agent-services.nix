# Public directory of integration choices. Nothing is connected by importing it.
{ pkgs, enable ? [] }:
let
  inherit (pkgs) lib;
  inherit (import ./cli-auth.nix) servers;
  local = {
    # mcp-nixos speaks 2026-07-28 natively; pin it for OpenCode so auto-probing
    # never falls back to the legacy initialize handshake.
    nixos = { package = import ./mcp-nixos { inherit pkgs; }; protocol = "2026-07-28"; };
    lean-lsp = { package = pkgs.lean-lsp-mcp; };
    # Signed-in agent work uses the shared persistent Chrome. Isolated browsers
    # remain the project-test path through playwright-cli.
    playwright = { package = pkgs.playwright-mcp; args = [ "--headless" "--isolated" ]; };
  };
  selected = lib.unique enable;
  server = name:
    if servers ? ${name} then servers.${name}
    else { command = local.${name}.package.meta.mainProgram; args = local.${name}.args or []; }
      // lib.optionalAttrs (local.${name} ? protocol) { inherit (local.${name}) protocol; };
in
assert lib.all (name: servers ? ${name} || local ? ${name}) selected;
{
  servers = lib.genAttrs selected server;
  packages = map (name: local.${name}.package) (builtins.filter (n: local ? ${n}) selected);
}
