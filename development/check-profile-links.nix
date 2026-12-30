# Home Manager links whole package outputs. Testing only /bin misses collisions
# between solver registrations, JavaScript dependencies and Python environments.
{ pkgs }:
let
  packages = pkgs.lib.concatMap (module: (import module { inherit pkgs; }).packages)
    [ ./groups/math.nix ./groups/proofs.nix ./groups/research.nix ./groups/quality.nix ];
  names = [ "gecode" "minizinc" "lean-explore" "paper-qa" "qmd" "playwright-cli" ];
  selected = builtins.filter (p: builtins.elem (pkgs.lib.getName p) names) packages;
  combined = pkgs.buildEnv {
    name = "profile-link-test";
    paths = selected ++ [ (import ../integrations/mcp-nixos { inherit pkgs; }) ];
    ignoreCollisions = false;
  };
in
assert builtins.length selected == builtins.length names;
pkgs.runCommand "check-profile-links" {} ''
  export HOME="$TMPDIR"
  export PATH=${combined}/bin:"$PATH"
  for tool in fzn-gecode minizinc lean-explore pqa qmd playwright-cli mcp-nixos; do
    test -x "${combined}/bin/$tool"
  done
  registration=${combined}/share/minizinc/solvers/gecode.msc
  test -x "$(${pkgs.jq}/bin/jq -er .executable "$registration")"
  printf 'var 1..3: x; constraint x > 1; solve minimize x; output [show(x)];\n' > test.mzn
  minizinc --solver gecode test.mzn > result
  grep -Fx 2 result
  for tool in lean-explore paper-qa mcp-nixos; do
    "${combined}/libexec/$tool/bin/python" -I -c 'import sys; assert sys.prefix != sys.base_prefix'
  done
  test -s ${combined}/libexec/qmd/package.json
  test -s ${combined}/libexec/playwright-cli/package.json
  touch "$out"
''
