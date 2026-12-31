# Defaults for an explicitly selected full Mac desktop. The caller owns
# the permission grants, monitor IDs, devices, account and application rules.
{ trusted ? false }:
let
  column = identifier: width: visible: ascending: { inherit identifier width visible ascending; };
in {
  sections = [
    "baseline" "finder-navigation" "text" "animation" "windows"
    "navigation" "editor-tools" "menu-tools" "quiet-desktop" "web-development"
    "finder-list" "finder-locations" "iso-short-date" "finder-hide-desktop" "short-screenshot-name" "desktop-details"
    "opaque-menus" "managed-login" "alt-tab-windows" "stats-refresh" "visible-menu-bar"
  ] ++ (if trusted then [
    "quiet-backup-prompts" "finder-no-icloud-warning" "finder-no-trash-warning"
  ] else []);
  finderList = {
    useRelativeDates = false;
    textSize = 13;
    iconSize = 16;
    columns = [
      (column "name" 300 true true)
      (column "ubiquity" 35 false false)
      (column "dateModified" 181 true false)
      (column "dateCreated" 181 false false)
      (column "size" 97 true false)
      (column "kind" 115 true true)
      (column "label" 100 false true)
      (column "version" 75 false true)
      (column "comments" 300 false true)
      (column "dateLastOpened" 200 false false)
      (column "shareOwner" 200 false false)
      (column "shareLastEditor" 200 false false)
      (column "dateAdded" 181 false false)
      (column "invitationStatus" 210 false false)
    ];
  };
  inspectFinderSidebar = true;
  nativeRex = trusted;
  claudeDesktop = true;
  releaseShortcuts = [ "spotlight" "inputSources" "spaces" "missionControl" "showDesktop" ];
  macos = {
    managedApps = true;
    ghostty = true;
    powerTerminal = true;
    linearMouse = true;
    mouseWheelPixels = 48;
    thaw = true;
    screenshotDirectory = "~/Pictures/Screenshots";
  };
}
