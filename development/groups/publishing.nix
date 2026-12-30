{ pkgs, ... }:
let
  host = pkgs.stdenv.hostPlatform;
  # Nixpkgs wires mmdc to Chromium on Linux. Use the pinned headless
  # browser on Apple silicon so a render needs no separate browser download.
  browser = pkgs.playwright-driver.components.chromium-headless-shell;
  mermaid = if host.system == "aarch64-darwin" then
    (pkgs.writeShellScriptBin "mmdc" ''
      export PUPPETEER_EXECUTABLE_PATH="''${PUPPETEER_EXECUTABLE_PATH:-${browser}/chrome-headless-shell-mac-arm64/chrome-headless-shell}"
      exec ${pkgs.mermaid-cli}/bin/mmdc "$@"
    '') // { inherit (pkgs.mermaid-cli) version; workstationReference = pkgs.mermaid-cli; }
  else pkgs.mermaid-cli;
in
{
  description = "Publish papers and handbooks with Quarto, Pandoc filters, mdBook, Graphviz and Mermaid.";
  workflow = "Use TeXLab, Tinymist and Harper for editor checks, then run `quarto render` or `mdbook build` in the project. Render a figure with `dot -Tsvg graph.dot -o graph.svg` or `mmdc -i graph.mmd -o graph.svg`. Run `arxiv_latex_cleaner` on a copy, inspect the resulting files and compile them before submission.";
  packages = with pkgs; [
    quarto pandoc-include pandoc-lua-filters arxiv-latex-cleaner
    texlab tinymist harper graphviz mdbook mdbook-mermaid mermaid
  ];
  external = pkgs.lib.optional (host.isDarwin && host.system != "aarch64-darwin")
    "Mermaid CLI requires PUPPETEER_EXECUTABLE_PATH pointing to a compatible browser";
}
