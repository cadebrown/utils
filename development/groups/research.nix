{ pkgs, ... }:
let
  supported = builtins.elem pkgs.stdenv.hostPlatform.system [ "aarch64-darwin" "x86_64-linux" ];
in
{
  description = "Search local Markdown, manage references and explore papers and notebooks with PaperQA and Marimo.";
  workflow = "Index a chosen notes directory with `qmd collection add ./notes --name notes`, then use `qmd search 'theorem' -c notes` without downloading models. Manage references with Papis or Zotero and open a notebook with `marimo edit notebook.py`. Before giving papers to `pqa`, check the configured model and embedding providers and whether the material can be shared with them. Verify citations against the original papers.";
  packages = [ pkgs.papis pkgs.marimo ] ++ pkgs.lib.optionals supported [
    (import ./scholar/qmd.nix { inherit pkgs; })
    (import ./scholar/zotero.nix { inherit pkgs; })
    (import ./scholar/python-tool.nix { inherit pkgs; name = "paper-qa"; command = "pqa"; })
  ];
  external = [
    "PaperQA model and embedding provider configuration. QMD vector search requires local model downloads."
  ] ++ pkgs.lib.optional (pkgs.stdenv.hostPlatform.system == "x86_64-linux") "Zotero's Linux wrapper uses Bubblewrap and requires user namespaces"
    ++ pkgs.lib.optional (!supported) "QMD, Zotero and PaperQA are pinned only for Apple silicon and x86-64 Linux";
}
