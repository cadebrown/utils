# Window-manager details for the complete desktop preset. The portable preset
# stays usable without an automation host, a browser package or a session unit.
{ theme, outputs ? [], rules ? [], screenCount ? 3, displayArrangements ? [] }:
let
  inherit (builtins) all attrNames concatStringsSep elem genList isAttrs isBool isString length map match toJSON toString;
  join = values: concatStringsSep "\n" values;
  numbers = genList (n: n + 1) 9;
  rank = n: if n <= 3 || screenCount == 1 then "main"
    else if n <= 6 || screenCount == 2 then "secondary" else "tertiary";
  workspace = n: let num = toString n; in ''
      { id = "6b8e0351-cc93-48e2-818c-af12c420100${num}", name = "${num}", layoutType = "niri", monitorAssignment = { type = "${rank n}" } },'';
  output = o:
    let
      scale = o.scale or 1.0;
      vrr = o.vrr or false;
    in
    assert isAttrs o && all (k: elem k [ "name" "scale" "mode" "vrr" ]) (attrNames o);
    assert match "[A-Za-z0-9._-]+" o.name != null;
    assert !o ? mode || match "[0-9]+x[0-9]+(@[0-9]+([.][0-9]+)?)?" o.mode != null;
    assert (builtins.isInt scale || builtins.isFloat scale) && scale >= 0.5 && scale <= 4 && isBool vrr;
    ''
      output ${toJSON o.name} {
          ${if o ? mode then "mode " + toJSON o.mode else ""}
          scale ${toJSON scale}
          ${if vrr then "variable-refresh-rate on-demand=true" else ""}
      }
    '';
  rule = r:
    assert all (k: elem k [ "bundleId" "layout" "workspace" "minWidth" "minHeight" ]) (attrNames r);
    assert match "[A-Za-z0-9][A-Za-z0-9._-]+" r.bundleId != null;
    assert !r ? layout || elem r.layout [ "float" "tile" "auto" ];
    assert !r ? workspace || elem r.workspace numbers;
    assert all (k: !(builtins.hasAttr k r) ||
      ((builtins.isInt r.${k} || builtins.isFloat r.${k}) && r.${k} > 0)) [ "minWidth" "minHeight" ];
    "    { bundleId = ${toJSON r.bundleId}, layout = ${toJSON (r.layout or "auto")}"
      + (if r ? workspace then ", assignToWorkspace = \"${toString r.workspace}\"" else "") + (if r ? minWidth then ", minWidth = ${toJSON r.minWidth}" else "")
      + (if r ? minHeight then ", minHeight = ${toJSON r.minHeight}" else "") + " },";
  float = bundleId: { inherit bundleId; layout = "float"; };
  appRules = rules ++ builtins.filter
    (r: !(elem r.bundleId (map (a: a.bundleId) rules)))
    (map float [ "com.apple.systempreferences" "com.apple.calculator" "com.apple.ColorSyncUtility"
      "com.apple.ActivityMonitor" "com.apple.DigitalColorMeter" "com.apple.finder.OpenAndSavePanelService"
      "com.apple.FontBook" "com.apple.ScreenCaptureUI" "com.apple.archiveutility" "com.raycast.macos" "com.1password.1password"
      "com.lwouis.alt-tab-macos" "com.lujjjh.LinearMouse" ]);
  unique = values: length (attrNames (builtins.listToAttrs (map (name: { inherit name; value = true; }) values))) == length values;
  # Convert the shared RGB swatch to the unit range used by OmniWM.
  component = offset: let
    digit = n: (builtins.stringLength (builtins.head (builtins.split (builtins.substring n 1 theme.accent)
      "0123456789abcdefABCDEF")));
    value = n: let x = digit n; in if x > 15 then x - 6 else x;
  in toJSON ((value offset * 16 + value (offset + 1)) / 255.0);
  accent = "{ red = ${component 1}, green = ${component 3}, blue = ${component 5}, alpha = 1.0 }";
  barHeight = 28;
  omniPolicy = import ./macos/omni-policy.nix { inherit accent displayArrangements barHeight; };
in
assert elem screenCount [ 1 2 3 ];
assert unique (map (o: o.name) outputs) && unique (map (r: r.bundleId) appRules);
{
  omniwm = ''
    -- This is a writable preference after adoption. Review edits before updating.
    return {
    ${omniPolicy}
      workspaces = {
    ${join (map workspace numbers)}
      },
      appRules = {
    ${join (map rule appRules)}
      },
  '';
  # The user file selects a profile. The bundled profile otherwise draws
  # a full-width 32-point bar overlapping the macOS menu.
  shell = ''
    return {
      profile = "default",
      profiles = {
        default = {
          theme = "native",
          leading = { "workspaces", "scratchpads" },
          center = {},
          trailing = {},
          widgets = {
            workspaces = {
              indicator = "underline", showColumnGroups = true,
              compact = false, hideInactiveIcons = false,
            },
          },
          workspaceBar = {
            position = "belowMenuBar", height = ${toString barHeight}, fullWidth = false,
            reserveLayoutSpace = true, backgroundOpacity = 0.1,
            showItemBackgrounds = true, systemStatsButton = false,
          },
        },
      },
    }
  '';
  niri = ''
    input {
        keyboard {
            repeat-delay 250
            repeat-rate 40
            numlock
        }
        mouse { accel-profile "flat"; }
        warp-mouse-to-focus
    }
    ${join (map output outputs)}
    ${join (map (n: ''workspace "${toString n}"'') numbers)}
    cursor {
        xcursor-theme "Bibata-Modern-Classic"
        xcursor-size 24
        hide-when-typing
    }
    layout {
        gaps 8
        background-color "${theme.background}"
        center-focused-column "never"
        preset-column-widths {
            proportion 0.33333
            proportion 0.5
            proportion 0.66667
            proportion 1.0
        }
        default-column-width { proportion 0.5; }
        focus-ring {
            width 2
            active-color "${theme.accent}"
            inactive-color "${theme.border}"
            urgent-color "${theme.red}"
        }
        tab-indicator {
            active-color "${theme.accent}"
            inactive-color "${theme.border}"
        }
    }
    overview { backdrop-color "${theme.panel}"; }
    prefer-no-csd
    hotkey-overlay { skip-at-startup; }
    screenshot-path "~/Pictures/Screenshots/shot_%Y%m%d_%H%M%S.png"
    window-rule {
        match app-id="firefox$" title="^Picture-in-Picture$"
        open-floating true
    }
  '';
}
