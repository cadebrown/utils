# A small shared palette. Change individual swatches or choose a native theme
# name for applications with their own theme engines.
overrides:
let
  defaults = {
    font = "Ubuntu";
    mono = "Ubuntu Mono";
    background = "#1a1b26";
    panel = "#16161e";
    foreground = "#c0caf5";
    muted = "#a9b1d6";
    border = "#444b6a";
    accent = "#7aa2f7";
    cyan = "#2ac3de";
    red = "#f7768e";
    green = "#9ece6a";
    yellow = "#e0af68";
    purple = "#bb9af7";
    vscode = "Tokyo Night";
    helix = "tokyonight";
    zed = "Tokyo Night";
    opacity = 0.90;
  };
  theme = defaults // overrides;
  validColor = s: builtins.isString s && builtins.match "#[a-fA-F0-9]{6}" s != null;
  validName = s: builtins.isString s && builtins.match "[A-Za-z0-9][A-Za-z0-9 _+.-]*" s != null;
in
assert builtins.all (name: builtins.hasAttr name defaults) (builtins.attrNames overrides)
  || throw "Unknown theme override";
assert builtins.all (name: validColor theme.${name}) [
  "background" "panel" "foreground" "muted" "border" "accent" "cyan" "red" "green" "yellow" "purple"
] || throw "Expected a #rrggbb theme color";
assert builtins.all (name: validName theme.${name}) [ "font" "mono" "vscode" "helix" "zed" ]
  || throw "Unsafe font or theme name";
assert builtins.isFloat theme.opacity && theme.opacity >= 0.5 && theme.opacity <= 1.0
  || throw "Terminal opacity must be a decimal from 0.5 through 1.0";
theme
