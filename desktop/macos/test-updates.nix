let
  settings = packages: (import ./updates.nix { inherit packages; }).preferences;
  expected = { SUEnableAutomaticChecks = false; SUAutomaticallyUpdate = false; };
  invalid = packages: !(builtins.tryEval (builtins.deepSeq (settings packages) true)).success;
in
assert settings [] == {};
assert settings [ "unknown" ] == {};
assert settings [ "rex-app" ] == { "com.superlogical.rex" = expected // {
  RexAppUpdateCheckFrequency = "manual";
  RexAppUpdateAutomation = "notify";
}; };
assert settings [ "tailscale-installer" ] == { "io.tailscale.ipn.macsys" = expected; };
assert settings [ "linearmouse" "linearmouse" "unknown" ] == { "com.lujjjh.LinearMouse" = expected; };
assert settings [ "hammerspoon" "thaw" ] == {
  "org.hammerspoon.Hammerspoon" = expected;
  "com.stonerl.Thaw" = expected;
};
assert builtins.length (builtins.attrNames (settings [
  "alt-tab-macos" "linearmouse" "qlmarkdown" "syntax-highlight" "thaw" "hammerspoon" "rex-app"
])) == 7;
assert invalid "linearmouse";
assert invalid [ 1 ];
true
