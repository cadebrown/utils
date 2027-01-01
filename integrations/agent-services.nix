# Public directory of integration choices. Nothing is connected by importing it.
{ pkgs, enable ? [] }:
let
  inherit (pkgs) lib;
  hosted = builtins.fromJSON (builtins.readFile ./mcp-endpoints.json);
  urls = {
    github = "https://api.githubcopilot.com/mcp/";
    openaiDeveloperDocs = "https://developers.openai.com/mcp";
    claude-docs = "https://platform.claude.com/docs/mcp";
    cloudflare = hosted.cloudflare.api;
    deepwiki = "https://mcp.deepwiki.com/mcp";
    context7 = "https://mcp.context7.com/mcp";
    grep = "https://mcp.grep.app";
    huggingface = "https://huggingface.co/mcp";
    asta = "https://asta-tools.allen.ai/mcp/v1";
  } // hosted.googleCloud
    // lib.mapAttrs' (name: url: lib.nameValuePair "google-${name}" url) hosted.google;
  # These providers require a registered OAuth app or a token. Use the CLI sign-in.
  cliAuth = { github = "github"; huggingface = "huggingface"; }
    // lib.mapAttrs (_: _: "google-cloud") hosted.googleCloud;
  local = {
    nixos = { package = import ./mcp-nixos { inherit pkgs; }; };
    lean-lsp = { package = pkgs.lean-lsp-mcp; };
    playwright = { package = pkgs.playwright-mcp; args = [ "--headless" "--isolated" ]; };
  };
  selected = lib.unique enable;
  server = name:
    if urls ? ${name} then { url = urls.${name}; }
      // lib.optionalAttrs (cliAuth ? ${name}) { cliAuth = cliAuth.${name}; }
    else { command = local.${name}.package.meta.mainProgram; args = local.${name}.args or []; };
in
assert lib.all (name: urls ? ${name} || local ? ${name}) selected;
{
  servers = lib.genAttrs selected server;
  packages = map (name: local.${name}.package) (builtins.filter (n: local ? ${n}) selected);
}
