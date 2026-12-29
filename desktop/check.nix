let
  render = import ./render.nix;
  base = render {};
  extra = render { clipboardHistory = true; };
  inputs = builtins.fromJSON (builtins.readFile ./bindings.json);
  bad = settings: !(builtins.tryEval (builtins.deepSeq (render settings) true)).success;
  hasHistory = result: builtins.any (row: row.optional) (builtins.fromJSON result.guide).bindings;
  first = builtins.head inputs;
in
assert base.niri == builtins.readFile ./niri.kdl;
assert base.omniwm == builtins.readFile ./settings.luau;
assert !hasHistory base && hasHistory extra;
assert builtins.length (builtins.split "cliphist" base.niri) == 1;
assert builtins.length (builtins.split "cliphist" extra.niri) > 1;
assert bad { terminalBundle = "not a bundle ID"; };
assert bad { terminalBundle = "com.apple.Safari"; };
assert bad { bindings = inputs ++ [first]; };
assert bad { bindings = inputs ++ [{action="New"; group="Example"; linux=["Super+B"]; niri="quit";}]; };
assert bad { bindings = inputs ++ [{action="New"; group="Example"; macos=["Right Option+B"]; omni="foo";}]; };
assert (render { browserBundle = "org.mozilla.firefox"; }).omniwm != base.omniwm;
assert import ./macos/test.nix == true;
true
