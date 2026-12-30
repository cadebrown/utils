{ pkgs
, clipboardHistory ? false
, clipboard ? {}
, sections ? [ "baseline" ]
, macos ? {}
, linuxOptions ? {}
, workstation ? false
, theme ? {}
, rexFirst ? false
, interactiveShell ? (if workstation then "zsh" else null)
, terminalBundle ? (if macos.ghostty or true then "com.mitchellh.ghostty" else "com.apple.Terminal")
, browserBundle ? "com.apple.Safari"
, ...
}:
let
  inherit (pkgs) lib;
  linux = pkgs.stdenv.hostPlatform.isLinux;
  style = import ./theme.nix theme;
  shell = import ../shell/interpreter.nix { inherit pkgs; name = interactiveShell; };
  apps = import ./macos (builtins.removeAttrs macos [ "rules" "thaw" "screenCount" ] // {
    inherit pkgs interactiveShell; theme = style;
  });
  keymap = import ./render.nix {
    inherit clipboardHistory terminalBundle browserBundle rexFirst workstation;
    theme = style;
    outputs = linuxOptions.outputs or [];
    rules = macos.rules or [];
    screenCount = macos.screenCount or 3;
  };
  complete = import ./session.nix {
    inherit pkgs shell macos linuxOptions clipboard keymap;
    theme = style;
    historyEnabled = clipboardHistory;
  };
  basic = with pkgs; [
    niri foot fuzzel firefox yazi tmux mako swaylock wireplumber playerctl cliphist wl-clipboard
  ] ++ lib.optional clipboardHistory (writeShellApplication {
    name = "pick-clipboard";
    runtimeInputs = [ cliphist fuzzel coreutils wl-clipboard ];
    text = builtins.readFile ./pick-clipboard;
  });
in
assert !(rexFirst || workstation) || (macos.ghostty or true) || throw "Rex preset needs the Ghostty fallback";
assert !workstation || interactiveShell != null;
{
  packages = lib.optional (interactiveShell != null) shell.package
    ++ lib.optionals (!linux) ([ pkgs.omniwm pkgs.terminal-notifier ] ++ apps.packages)
    ++ (if workstation then complete.packages else lib.optionals linux basic);
  files = {
    ".config/setup/keys.json" = keymap.guide;
  } // (if linux then {
    ".config/niri/config.kdl" = keymap.niri;
  } // lib.optionalAttrs (!workstation && interactiveShell != null) {
    ".config/foot/foot.ini" = ''
      [main]
      shell=${shell.path} -l
      font=${style.mono}:size=14
      pad=8x8 center
      [scrollback]
      lines=50000
    '';
  } else apps.files // {
    ".config/setup/templates/omniwm-settings.luau" = keymap.omniwm;
  }) // lib.optionalAttrs workstation complete.files;
  homeManager = if workstation then complete.homeManager else {};
  systemModule = if workstation then complete.systemModule else {};
  darwinDefaults = lib.recursiveUpdate
    (import ./darwin.nix { inherit sections; }) (if linux then {} else apps.darwinDefaults);
}
