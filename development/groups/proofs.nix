{ pkgs, ... }:
let
  supported = builtins.elem pkgs.stdenv.hostPlatform.system [ "aarch64-darwin" "x86_64-linux" ];
in
{
  description = "Search Lean declarations, build a Lean Blueprint and check a formalization in its project toolchain.";
  workflow = "Use `lean-explore search 'natural number addition'` for public queries and check names in the pinned project. In a trusted Mathlib project run `lake exe cache get`, `lake build` and then `leanblueprint checkdecls` if it has a blueprint. Compare the exact statement with the claim, rule out proof holes and audit `#print axioms`. Report certification as incomplete unless a matching independent `lean4checker --fresh` run also passes on the delivered artifact.";
  packages = [ pkgs.leanblueprint ] ++ pkgs.lib.optional supported (import ./scholar/python-tool.nix {
    inherit pkgs;
    name = "lean-explore";
    command = "lean-explore";
  });
  external = [
    "Project Lean toolchain, Mathlib cache and matching independent lean4checker for certification"
    "Lean Explore search uses its hosted API. Local semantic search requires separate model dependencies and data."
  ] ++ pkgs.lib.optional pkgs.stdenv.hostPlatform.isDarwin "The Lean Explore FAISS wheel requires macOS 15 or later"
    ++ pkgs.lib.optional (!supported) "Lean Explore wheels are pinned only for Apple silicon and x86-64 Linux";
}
