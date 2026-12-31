# Selection alone never installs an MDM profile or grants a permission.
{ packages, ... }:
let
  domains = {
    alt-tab-macos = "com.lwouis.alt-tab-macos";
    linearmouse = "com.lujjjh.LinearMouse";
    qlmarkdown = "org.sbarex.QLMarkdown";
    syntax-highlight = "org.sbarex.SourceCodeSyntaxHighlight";
    thaw = "com.stonerl.Thaw";
    peekaboo = "boo.peekaboo.mac";
    obs-studio = "com.obsproject.obs-studio";
    hammerspoon = "org.hammerspoon.Hammerspoon";
    rex-app = "com.superlogical.rex";
    tailscale-installer = "io.tailscale.ipn.macsys";
  };
  has = name: builtins.elem name packages;
  selected = builtins.filter has (builtins.attrNames domains);
  google = (if has "google-chrome" then { "com.google.Chrome".UpdateDefault = 2; } else {})
    // (if has "google-drive" then { "com.google.drivefs".UpdateDefault = 2; } else {});
in
assert builtins.isList packages && builtins.all builtins.isString packages
  || throw "updates.nix: packages must be a list of package-name strings";
{
  preferences = builtins.listToAttrs (map (name: {
    name = domains.${name};
    value = { SUEnableAutomaticChecks = false; SUAutomaticallyUpdate = false; }
      # Peekaboo reconfigures Sparkle at startup from its own stored flag.
      // (if name == "peekaboo" then { autoUpdateEnabled = false; } else {})
      // (if name == "rex-app" then {
        # Rex 1.0.2 reconciles Sparkle from its own schedule and automation level.
        RexAppUpdateCheckFrequency = "manual";
        RexAppUpdateAutomation = "notify";
      } else {});
  }) selected);

  # An explicit, system-wide nix-darwin selection. Never mix system values
  # into the per-user preference transaction.
  systemPreferences = if has "firefox-bin" then {
    "/Library/Preferences/org.mozilla.firefox" = {
      EnterprisePoliciesEnabled = true;
      ManualAppUpdateOnly = true;
    };
  } else {};

  # Review inputs for an eligible, enrolled device. These are payload
  # fragments, not ordinary user defaults or installable profiles.
  managedPayloads =
    (if has "raycast" then { "com.raycast.macos".DisableAutomaticUpdates = true; } else {})
    // (if has "claude-desktop" then {
      "com.anthropic.claudefordesktop".disableAutoUpdates = true;
    } else {})
    // (if google != {} then { "com.google.Keystone".updatePolicies = google; } else {});
}
