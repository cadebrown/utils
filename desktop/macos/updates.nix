# Opt-in updater preferences for known Sparkle app bundles. See updates.md for
# tested versions and limitations. Package names are profile names, not paths.
{ packages, ... }:
let
  domains = {
    alt-tab-macos = "com.lwouis.alt-tab-macos";
    linearmouse = "com.lujjjh.LinearMouse";
    qlmarkdown = "org.sbarex.QLMarkdown";
    syntax-highlight = "org.sbarex.SourceCodeSyntaxHighlight";
    thaw = "com.stonerl.Thaw";
    hammerspoon = "org.hammerspoon.Hammerspoon";
    rex-app = "com.superlogical.rex";
    tailscale-installer = "io.tailscale.ipn.macsys";
  };
  selected = builtins.filter (name: builtins.elem name packages) (builtins.attrNames domains);
in
assert builtins.isList packages && builtins.all builtins.isString packages
  || throw "updates.nix: packages must be a list of package-name strings";
{
  preferences = builtins.listToAttrs (map (name: {
    name = domains.${name};
    value = { SUEnableAutomaticChecks = false; SUAutomaticallyUpdate = false; }
      // (if name == "rex-app" then {
        # Rex 1.0.2 reconciles Sparkle from its own schedule and automation level.
        RexAppUpdateCheckFrequency = "manual";
        RexAppUpdateAutomation = "notify";
      } else {});
  }) selected);
}
