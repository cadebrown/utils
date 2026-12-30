# Window-manager details for the complete desktop preset. The portable preset
# stays usable without an automation host, a browser package or a session unit.
{ theme, outputs ? [], rules ? [], screenCount ? 3 }:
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
    assert all (k: elem k [ "bundleId" "layout" "workspace" ]) (attrNames r);
    assert match "[A-Za-z0-9][A-Za-z0-9._-]+" r.bundleId != null;
    assert !r ? layout || elem r.layout [ "float" "tile" "auto" ];
    assert !r ? workspace || elem r.workspace numbers;
    "    { bundleId = ${toJSON r.bundleId}, layout = ${toJSON (r.layout or "auto")}"
      + (if r ? workspace then ", assignToWorkspace = \"${toString r.workspace}\"" else "") + " },";
  float = bundleId: { inherit bundleId; layout = "float"; };
  appRules = rules ++ builtins.filter
    (r: !(elem r.bundleId (map (a: a.bundleId) rules)))
    (map float [ "com.apple.systempreferences" "com.apple.calculator" "com.apple.ColorSyncUtility"
      "com.apple.ActivityMonitor" "com.apple.DigitalColorMeter" "com.apple.finder.OpenAndSavePanelService"
      "com.apple.FontBook" "com.apple.ScreenCaptureUI" "com.raycast.macos" "com.1password.1password"
      "com.lwouis.alt-tab-macos" "com.linearmouse.LinearMouse" ]);
  unique = values: length (attrNames (builtins.listToAttrs (map (name: { inherit name; value = true; }) values))) == length values;
  # Convert the shared RGB swatch to the unit range used by OmniWM.
  component = offset: let
    digit = n: (builtins.stringLength (builtins.head (builtins.split (builtins.substring n 1 theme.accent)
      "0123456789abcdefABCDEF")));
    value = n: let x = digit n; in if x > 15 then x - 6 else x;
  in toJSON ((value offset * 16 + value (offset + 1)) / 255.0);
  accent = "{ red = ${component 1}, green = ${component 3}, blue = ${component 5}, alpha = 1.0 }";
in
assert elem screenCount [ 1 2 3 ];
assert unique (map (o: o.name) outputs) && unique (map (r: r.bundleId) appRules);
{
  omniwm = ''
    -- This is a writable preference after adoption. Review edits before updating.
    return {
      general = { defaultLayoutType = "niri", hotkeysEnabled = true, ipcEnabled = true, animationsEnabled = false, updateChecksEnabled = false },
      gaps = { size = 8.0 },
      clipboard = { historyEnabled = false },
      niri = {
        defaultContainerPrimarySpan = 0.5, containerPrimarySpanPresets = { 1/3, 1/2, 2/3, 1.0 },
        centerFocusedColumn = "never", alwaysCenterSingleColumn = true,
        fitToVisibleContainerCount = true, visibleContainerCount = 2, allowOverscroll = false,
        keepStripEndsOnScreen = true, keepSizesOnDisplayMove = true,
      },
      borders = { enabled = true, width = 2.0, color = ${accent} },
      workspaceBar = {
        enabled = true, position = "belowMenuBar", reserveLayoutSpace = true, height = 24.0,
        showLabels = true, hoverPreviewsEnabled = true, notificationBadges = "off", accentColor = ${accent},
      },
      workspaces = {
    ${join (map workspace numbers)}
      },
      appRules = {
    ${join (map rule appRules)}
      },
  '';
  shell = ''
    return {
      leading = { "workspaces", "scratchpads" },
      center = {},
      trailing = {},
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
