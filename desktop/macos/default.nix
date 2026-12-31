{
  pkgs,
  ghostty ? true,
  powerTerminal ? false,
  theme ? import ../theme.nix {},
  interactiveShell ? null,
  linearMouse ? false,
  pointerSchemes ? [],
  mouseWheelPixels ? 24,
  finderFavorites ? [ "~/Downloads" "~/Documents" "/Applications" ],
  screenshotDirectory ? null,
}:
let
  shell = import ../../shell/interpreter.nix { inherit pkgs; name = interactiveShell; };
  # The Favorites checklist has one folder per line. Neither path is shell input.
  folder = value:
    builtins.isString value
    && builtins.match "(~|~?/[^[:cntrl:]]*)" value != null
    && builtins.all (part: part != "." && part != "..") (builtins.split "/" value);
in
assert builtins.isInt mouseWheelPixels && mouseWheelPixels > 0
  || throw "mouseWheelPixels must be a positive integer";
assert (pointerSchemes == [] || linearMouse) && (import ./pointer-schemes.nix pointerSchemes)
  || throw "pointerSchemes requires linearMouse and valid device-specific pointer or scroll settings";
assert builtins.isList finderFavorites && builtins.all folder finderFavorites
  || throw "finderFavorites requires a list of absolute or ~/ folder names without control characters or dot segments";
assert screenshotDirectory == null || folder screenshotDirectory
  || throw "screenshotDirectory requires an absolute or ~/ folder name without control characters or dot segments";
{
  packages = if ghostty then [ pkgs.ghostty-bin pkgs.ubuntu-classic ] else [];
  files =
    (if ghostty then {
      ".config/ghostty/config.ghostty" = builtins.replaceStrings
        [ "Ubuntu Mono" "copy-on-select = none" ]
        [ theme.mono (if powerTerminal then "copy-on-select = clipboard" else "copy-on-select = none") ]
        (builtins.readFile ./config.ghostty) + (if powerTerminal then ''
          window-padding-x = 8
          window-padding-y = 6
          background-blur = 20
          confirm-close-surface = false
          cursor-style = bar
          cursor-style-blink = false
          mouse-hide-while-typing = true
          bell-features = no-system,no-audio,no-attention,no-title,no-border
          clipboard-write = allow
          shell-integration-features = no-cursor,sudo,title
        '' else "") + ''
        background = ${theme.background}
        foreground = ${theme.foreground}
        cursor-color = ${theme.accent}
      '' +
        (if interactiveShell != null then ''
          command = ${shell.path} -l
          shell-integration = ${shell.integration}
        '' else "");
    } else {})
    // (if linearMouse then {
      ".config/setup/templates/linearmouse.json" = let
        base = builtins.fromJSON (builtins.readFile ./linearmouse.json);
        adjust = rule: if (rule."if".device.category or null) != "mouse" then rule else
          rule // { scrolling = rule.scrolling // {
            distance = rule.scrolling.distance // { vertical = "${toString mouseWheelPixels}px"; };
          }; };
      in builtins.toJSON (base // { schemes = map adjust base.schemes ++ pointerSchemes; }) + "\n";
    } else {})
    // (if finderFavorites != [] then {
      ".config/setup/templates/finder-favorites.txt" = builtins.concatStringsSep "\n" finderFavorites + "\n";
    } else {});

  darwinDefaults =
    (if linearMouse then {
      NSGlobalDomain."com.apple.swipescrolldirection" = true;
    } else {})
    // (if screenshotDirectory != null then {
      screencapture = { location = screenshotDirectory; target = "file"; };
    } else {});
}
