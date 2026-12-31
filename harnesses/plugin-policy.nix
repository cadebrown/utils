# Inventory is deliberately broader than settings ownership. A bundled plugin
# must come from its client, and competing language providers need a decision.
{ lib, mac, expanded ? false, claudeExtras ? [] }:
let
  inherit (builtins) attrNames elem filter length map;
  names = marketplace: map (n: "${n}@${marketplace}");
  codex = names "openai-curated" [
    "openai-developers" "plugin-eval" "build-web-apps" "build-web-data-visualization"
    "game-studio" "github"
  ] ++ lib.optional expanded "codex-security@openai-curated";
  bundled = lib.optionals (expanded && mac) (
    names "openai-bundled" [
      "browser" "chrome" "codex-app-tools" "computer-use" "latex" "plan"
      "unified-computer-use" "visualize"
    ] ++ names "openai-primary-runtime" [
      "documents" "pdf" "presentations" "spreadsheets" "template-creator"
    ]
  );
  official = names "claude-plugins-official" [
    "math-olympiad" "claude-md-management" "plugin-dev" "mcp-server-dev" "hookify" "agent-sdk-dev"
  ];
  alternate = names "claude-plugins-official" [
    "clangd-lsp" "pyright-lsp" "rust-analyzer-lsp" "typescript-lsp"
  ] ++ names "lean4-skills" [ "lean4" ];
  available = names "trailofbits" [
    "c-review" "dimensional-analysis" "mutation-testing" "rust-review"
    "static-analysis" "testing-handbook-skills" "writing-lean-proofs"
  ] ++ names "debug-skill-marketplace" [ "debugging-code" ]
    ++ names "openai-codex" [ "codex" ];
  markets = {
    claude-plugins-official = { repo = "anthropics/claude-plugins-official"; };
    # Commit-pinned GitHub marketplace support requires Claude Code >= 2.1.324.
    # A marketplace pin does not pin external downloads referenced by a plugin.
    trailofbits = {
      repo = "trailofbits/skills";
      ref = "e4dd0bb5b15535f7c5a0834187dffba6ac37e4ff";
    };
    debug-skill-marketplace = {
      repo = "AlmogBaku/debug-skill";
      ref = "26ef325fe2188209d053f42a6ca0000942a94932";
    };
    openai-codex = {
      repo = "openai/codex-plugin-cc";
      ref = "db52e28f4d9ded852ab3942cea316258ae4ef346";
    };
    lean4-skills = {
      repo = "cameronfreer/lean4-skills";
      ref = "3f913c66251b8712bb58e6ce83a453fa96e3f94f";
    };
  };
  marketOf = id: builtins.elemAt (lib.splitString "@" id) 1;
  enabled = official ++ claudeExtras;
  active = lib.filterAttrs (name: _: elem name (map marketOf enabled)) markets;
  other = lib.optionals expanded (filter (id: !(elem id enabled)) (available ++ alternate));
  describe = client: mode: ids: lib.genAttrs ids (id: {
    inherit client mode;
    marketplace = marketOf id;
  });
  entries = describe "codex" "native" codex
    // describe "codex" "bundled" bundled
    // describe "claude-code" "native" enabled
    // describe "claude-code" "review" other;
  notes = {
    native = "Check installation through the native plugin manager. Settings request enablement.";
    bundled = "Supplied by the desktop runtime. Verify availability there. No second installation.";
    review = "Recorded for review. No enable or disable request. Check overlapping providers first.";
  };
in
assert builtins.isBool expanded;
assert builtins.isList claudeExtras && (expanded || claudeExtras == []);
assert length (lib.unique claudeExtras) == length claudeExtras;
assert lib.all (id: elem id (available ++ alternate)) claudeExtras;
assert length (attrNames entries) == length (codex ++ bundled ++ enabled ++ other);
{
  codexSettings = lib.genAttrs codex (_: { enabled = true; });
  claudeSettings = {
    enabledPlugins = lib.genAttrs enabled (_: true);
    extraKnownMarketplaces = lib.mapAttrs (_: origin: {
      source = { source = "github"; } // origin;
      autoUpdate = false;
    }) active;
  };
  catalog = lib.mapAttrs (_: record: notes.${record.mode}) entries;
  manifest = {
    schemaVersion = 1;
    inherit entries;
    claudeSources = if expanded then markets else active;
  };
}
