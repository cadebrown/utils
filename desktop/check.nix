let
  render = import ./render.nix;
  base = render {};
  rex = render { rexFirst = true; };
  rexRows = (builtins.fromJSON rex.guide).bindings;
  extra = render { clipboardHistory = true; };
  inputs = builtins.fromJSON (builtins.readFile ./bindings.json);
  bad = settings: !(builtins.tryEval (builtins.deepSeq (render settings) true)).success;
  hasHistory = result: builtins.any (row: row.optional) (builtins.fromJSON result.guide).bindings;
  first = builtins.head inputs;
in
assert base.niri == builtins.readFile ./niri.kdl;
assert base.omniwm == builtins.readFile ./settings.luau;
assert !hasHistory base && hasHistory extra;
assert rex.niri == base.niri;
assert (builtins.elemAt rexRows 0).macos == [ "Right Option+Return" ];
assert (builtins.elemAt rexRows 1).macos == [ "Right Option+Shift+Return" ];
assert builtins.length (builtins.split "openApp[.]com[.]superlogical[.]rex" rex.omniwm) == 3;
assert bad { rexFirst = true; terminalBundle = "com.example.Other"; };
assert bad { rexFirst = true; browserBundle = "com.superlogical.rex"; };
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
