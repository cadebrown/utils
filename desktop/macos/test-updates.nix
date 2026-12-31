let
  settings = packages: (import ./updates.nix { inherit packages; }).preferences;
  policies = packages: import ./updates.nix { inherit packages; };
  all = policies [ "google-chrome" "google-drive" "firefox-bin" "raycast" "claude-desktop" ];
  expected = { SUEnableAutomaticChecks = false; SUAutomaticallyUpdate = false; };
  invalid = packages: !(builtins.tryEval (builtins.deepSeq (settings packages) true)).success;
in
assert all.preferences == {};
assert (policies []).systemPreferences == {};
assert (policies []).managedPayloads == {};
assert all.systemPreferences == {
  "/Library/Preferences/org.mozilla.firefox" = {
    EnterprisePoliciesEnabled = true;
    ManualAppUpdateOnly = true;
  };
};
assert all.managedPayloads == {
  "com.google.Keystone".updatePolicies = {
    "com.google.Chrome".UpdateDefault = 2;
    "com.google.drivefs".UpdateDefault = 2;
  };
  "com.raycast.macos".DisableAutomaticUpdates = true;
  "com.anthropic.claudefordesktop".disableAutoUpdates = true;
};
assert (policies [ "google-chrome" ]).managedPayloads."com.google.Keystone".updatePolicies
  == { "com.google.Chrome".UpdateDefault = 2; };
assert settings [] == {};
assert settings [ "unknown" ] == {};
assert settings [ "rex-app" ] == { "com.superlogical.rex" = expected // {
  RexAppUpdateCheckFrequency = "manual";
  RexAppUpdateAutomation = "notify";
}; };
assert settings [ "peekaboo" ] == {
  "boo.peekaboo.mac" = expected // { autoUpdateEnabled = false; };
};
assert settings [ "obs-studio" ] == { "com.obsproject.obs-studio" = expected; };
assert settings [ "tailscale-installer" ] == { "io.tailscale.ipn.macsys" = expected; };
assert settings [ "linearmouse" "linearmouse" "unknown" ] == { "com.lujjjh.LinearMouse" = expected; };
assert settings [ "hammerspoon" "thaw" ] == {
  "org.hammerspoon.Hammerspoon" = expected;
  "com.stonerl.Thaw" = expected;
};
assert builtins.length (builtins.attrNames (settings [
  "alt-tab-macos" "linearmouse" "qlmarkdown" "syntax-highlight" "thaw" "hammerspoon" "rex-app"
  "peekaboo" "obs-studio"
])) == 9;
assert invalid "linearmouse";
assert invalid [ 1 ];
true
