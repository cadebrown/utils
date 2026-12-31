# Translate only the user domains selected by this profile. Unknown or
# overlapping keys must be reviewed before changing their owner.
{ lib, defaults }:
let
  domains = {
    ActivityMonitor = "com.apple.ActivityMonitor";
    NSGlobalDomain = "NSGlobalDomain";
    WindowManager = "com.apple.WindowManager";
    dock = "com.apple.dock";
    finder = "com.apple.finder";
    menuExtraClock = "com.apple.menuextra.clock";
    screencapture = "com.apple.screencapture";
    spaces = "com.apple.spaces";
    universalaccess = "com.apple.universalaccess";
  };
  add = existing: next: let
    both = builtins.attrNames (builtins.intersectAttrs existing next);
  in if both == [] then existing // next else
    throw "Duplicate macOS preference key: ${lib.concatStringsSep ", " both}";
  raw = defaults.CustomUserPreferences or {};
  # Match the system utility's container lookup only for the four tested
  # toggles. Previously issued all-host receipts keep their original identity.
  safari = raw."com.apple.Safari" or {};
  keys = [ "IncludeDevelopMenu" "WebKitDeveloperExtrasEnabledPreferenceKey"
    "WebKitPreferences.developerExtrasEnabled" "ShowFullURLInSmartSearchField" ];
  scoped = lib.filterAttrs (key: _: builtins.elem key keys) safari;
  unscoped = builtins.removeAttrs safari keys;
  custom = if scoped == {} then raw else
    assert !(raw ? "com.apple.Safari@Container");
    (builtins.removeAttrs raw [ "com.apple.Safari" ]) // {
      "com.apple.Safari@Container" = scoped;
    } // lib.optionalAttrs (unscoped != {}) { "com.apple.Safari" = unscoped; };
  regular = builtins.removeAttrs defaults [ "CustomUserPreferences" ];
  # nix-darwin normalizes this Finder option before invoking defaults.
  # Keep the staged form identical to the native preference representation.
  finderLocations = {
    Computer = "PfCm"; "OS volume" = "PfVo"; Home = "PfHm";
    Desktop = "PfDe"; Documents = "PfDo"; Recents = "PfAF";
    "iCloud Drive" = "PfID"; Other = "PfLo";
  };
  insert = acc: section: let
    name = domains.${section} or (throw "No reviewed user domain for ${section}");
    values = regular.${section};
    normalized = if section == "finder" && values ? NewWindowTarget then
      values // { NewWindowTarget = finderLocations.${values.NewWindowTarget}; }
    else values;
  in acc // {
    "${name}" = add (acc.${name} or {}) normalized;
  };
in lib.foldl' insert custom (builtins.attrNames regular)
