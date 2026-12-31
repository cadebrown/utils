# Native configs and the searchable reference use the same action list.
{ clipboardHistory ? false
, rexFirst ? false
, workstation ? false
, theme ? import ./theme.nix {}
, outputs ? []
, rules ? []
, screenCount ? 3
, displayArrangements ? []
, terminalBundle ? "com.mitchellh.ghostty"
, browserBundle ? "com.apple.Safari"
, bindings ? builtins.fromJSON (builtins.readFile ./bindings.json)
}:
let
  inherit (builtins) all attrNames concatMap concatStringsSep filter head length map match readFile replaceStrings toJSON;
  unique = values: length (attrNames (builtins.listToAttrs (map (name: { inherit name; value = true; }) values))) == length values;
  validID = id: match "[A-Za-z0-9][A-Za-z0-9._-]*" id != null;
  normalize = row:
    let
      override = if (row.omni or "") == "openApp.com.mitchellh.ghostty" && terminalBundle != "com.mitchellh.ghostty" then terminalBundle
        else if (row.omni or "") == "openApp.com.apple.Safari" && browserBundle != "com.apple.Safari" then browserBundle
        else null;
    in {
      macos = []; linux = []; optional = false; note = "";
    } // row // (if override == null then {} else {
      omni = "openApp.${override}";
      note = "macOS application ID: ${override}";
    });
  # Keep the Linux action and use a separate chord for the Mac fallback.
  rexBindings = builtins.fromJSON (readFile ./rex-bindings.json);
  base = if !(rexFirst || workstation) then bindings else concatMap (row:
    if row.action == "Open terminal" then rexBindings else [ row ]) bindings;
  changes = builtins.fromJSON (readFile ./workstation-bindings.json);
  actions = map (row: row.action) base;
  overlay = builtins.listToAttrs (map (row: { name = row.action; value = row; }) changes);
  selected = if !workstation then base else
    map (row: overlay.${row.action} or row) base ++ filter (row: !(builtins.elem row.action actions)) changes;
  rows = map normalize selected;
  preset = import ./workstation.nix { inherit theme outputs rules screenCount displayArrangements; };
  enabled = filter (r: clipboardHistory || (!r.optional && r.action != "Search clipboard history")) rows;
  valid = row:
    builtins.isBool row.optional && row.action != "" && row.group != "" && (row.linux != [] || row.macos != [])
    && ((row.linux != []) == (row ? niri))
    && ((row.macos != []) == (row ? omni || row ? owner))
    && (!(row ? owner) || (workstation && !(row ? omni) && builtins.elem row.owner [ "automation" "Rex" "AltTab" "Raycast" ]))
    && (row.macos != [] -> length row.macos == 1 && validID (row.omni or row.owner))
    && all (key: match "[a-zA-Z0-9_ +.-]+" key != null) (row.macos ++ row.linux);
  mac = filter (r: r ? omni) enabled;
  linuxChord = key: replaceStrings [ "Super+" ] [ "Mod+" ] key;
  kdl = row: map (key:
    let flags = if row ? flags then " " + row.flags else "";
        target = match "(focus-workspace|move-column-to-workspace) ([1-9])" (row.niri or "");
        cmd = if workstation && target != null then head target + " " + toJSON (builtins.elemAt target 1) else row.niri;
        title = if workstation && row.group == "Launch" then " hotkey-overlay-title=" + toJSON row.action else "";
    in "    ${linuxChord key}${flags}${title} { ${cmd}; }") row.linux;
  luau = row: "    { id = ${toJSON row.omni}, binding = ${toJSON (head row.macos)} },";
  public = row: { inherit (row) group action macos linux note optional; };
in
assert builtins.isBool workstation && (!workstation || (terminalBundle == "com.mitchellh.ghostty" && browserBundle == "com.apple.Safari"))
  || throw "The workstation preset supplies its own Rex and Chrome launches";
assert workstation || displayArrangements == [] || throw "displayArrangements requires the workstation preset";
assert unique (map (row: row.action) changes);
assert builtins.isBool clipboardHistory && builtins.isBool rexFirst;
assert !rexFirst || (terminalBundle == "com.mitchellh.ghostty"
  && length (filter (row: row.action == "Open terminal") bindings) == 1)
  || throw "The Rex preset requires the standard terminal action and Ghostty fallback";
assert validID terminalBundle && validID browserBundle;
assert all valid rows;
assert unique (map (r: r.omni) mac) || throw "Duplicate OmniWM action";
assert unique (concatMap (r: r.macos) rows) || throw "Conflicting OmniWM shortcuts";
assert unique (map linuxChord (concatMap (r: r.linux) rows)) || throw "Conflicting niri shortcuts";
{
  guide = toJSON { schemaVersion = 1; bindings = map public enabled; };
  omniwm = (if workstation then preset.omniwm else readFile ./layout.luau) + "  hotkeys = {\n" + concatStringsSep "\n" (map luau mac) + "\n  },\n}\n";
  shell = if workstation then preset.shell else "";
  niri = (if workstation then preset.niri else readFile ./layout.kdl) + (if !workstation && clipboardHistory then ''
    spawn-at-startup "wl-paste" "--type" "text" "--watch" "cliphist" "store"
    spawn-at-startup "wl-paste" "--type" "image" "--watch" "cliphist" "store"
  '' else "") + (if workstation then "" else ''spawn-at-startup "mako"
  '') + ''
    binds {
  '' + concatStringsSep "\n" (concatMap kdl enabled) + "\n}\n";
}
