{ pkgs, ... }:
let
  rustServers = import ./services/rust.nix { inherit pkgs; };
in {
  description = "Find Rust crates and docs, query arXiv, and choose Wolfram, Lean, Blender or browser tools.";
  workflow = "Use `crates` for release and dependency metadata, `rust-docs` for exact-version items and source, or `cargo search` from a terminal. Only generate local rustdoc for trusted crates. Use the locked version for `cargo info NAME@VERSION` and docs.rs/NAME/VERSION. Use `arxiv-search 'ti:proof'` for JSON metadata and wait at least three seconds between calls. Use the local `wolfram` integration for math, notebooks and reproducible calculations. Reserve `wolfram-cloud` and Lean Explore for public queries. Never forward a failed local calculation to a hosted service automatically. Verify Lean declarations locally with `lake env lean File.lean`. Run trusted scripts with `blender --background --factory-startup --python-exit-code 1 --python scene.py`. Use Playwright or agent-browser with an isolated browser session.";
  packages = [
    (pkgs.writeShellScriptBin "wolfram-local-mcp" (builtins.readFile ./services/wolfram-local-mcp))
    (pkgs.writeShellScriptBin "arxiv-search" ''
      exec ${pkgs.python3}/bin/python3 -I ${./services/arxiv_search.py} "$@"
    '')
  ] ++ rustServers;
  servers = {
    lean-explore.url = "https://www.leanexplore.com/mcp";
    wolfram.command = "wolfram-local-mcp";
    wolfram-cloud.url = "https://agenttools.wolfram.com/mcp";
  } // pkgs.lib.optionalAttrs (rustServers != []) {
    rust-docs.command = "rust-docs-mcp";
    crates = { command = "cratesio-mcp"; args = [ "--transport" "stdio" ]; };
  };
  external = [
    "Optional Rust documentation builds require a compatible nightly. Cargo build scripts and procedural macros can run during these builds."
    "Local Wolfram computations need a licensed kernel and AgentTools. Set WOLFRAM_KERNEL if its executable is outside the standard location."
    "Network access for arXiv, docs.rs, crates.io and the optional hosted Lean Explore and Wolfram tools"
    "For local workflows, select the relevant Rust, Lean, Blender or browser tools and their runtime prerequisites"
  ];
}
