# Shared by the service selector, header helpers and stdio adapters. The
# bridge accepts canonical names only. A client may display a different name.
let
  inherit (builtins) attrNames filter listToAttrs map mapAttrs;
  hosted = builtins.fromJSON (builtins.readFile ./mcp-endpoints.json);
  reserved = builtins.fromJSON (builtins.readFile ./mcp-reserved.json);
  workspace = listToAttrs (map (key: {
    name = "google-${key}";
    value = { url = hosted.google.${key}; cliAuth = "google-workspace"; };
  }) (attrNames hosted.google));
  signed = {
    github = { url = "https://api.githubcopilot.com/mcp/"; cliAuth = "github"; };
    huggingface = { url = "https://huggingface.co/mcp"; cliAuth = "huggingface"; };
  } // mapAttrs (_: url: { inherit url; cliAuth = "google-cloud"; }) hosted.googleCloud
    // workspace;
  unsigned = {
    openaiDeveloperDocs.url = "https://developers.openai.com/mcp";
    claude-docs.url = "https://platform.claude.com/docs/mcp";
    cloudflare.url = hosted.cloudflare.api;
    deepwiki.url = "https://mcp.deepwiki.com/mcp";
    context7.url = "https://mcp.context7.com/mcp";
    grep.url = "https://mcp.grep.app";
    asta.url = "https://asta-tools.allen.ai/mcp/v1";
  };
in
assert builtins.all (name: builtins.elem name reserved) (attrNames unsigned);
assert builtins.all (name: !(signed ? ${name})) reserved;
{
  servers = signed // unsigned;
  resolve = name: server:
    let matches = filter (key: signed.${key} == server) (attrNames signed);
    in if builtins.elem name reserved || builtins.length matches != 1 then null
       else if signed ? ${name} && name != builtins.head matches then null
       else builtins.head matches;
}
