{ pkgs
, clipboardHistory ? false
, clipboard ? {}
, sections ? [ "baseline" ]
, finderList ? null
, releaseShortcuts ? []
, nativeRex ? false
, rexFontPointSize ? null
, claudeDesktop ? false
, inspectFinderSidebar ? false
, unityChannel ? "stable"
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
  apps = import ./macos (builtins.removeAttrs macos [
    "rules" "thaw" "screenCount" "managedApps" "signedStats" "systemApps" "displayArrangements" "captureAllDisplays" "guardShortcuts"
  ] // {
    inherit pkgs interactiveShell; theme = style;
  });
  keymap = import ./render.nix {
    inherit clipboardHistory terminalBundle browserBundle rexFirst workstation;
    theme = style;
    outputs = linuxOptions.outputs or [];
    rules = macos.rules or [];
    screenCount = macos.screenCount or 3;
    displayArrangements = macos.displayArrangements or [];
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
    ++ lib.optional (!linux && inspectFinderSidebar) (import ./macos/sidebar { inherit pkgs; })
    ++ lib.optionals (!linux && (macos.managedApps or false)) (
      let bundle = import ./macos/managed-apps { inherit pkgs; };
      in [ bundle.chatgpt bundle.claude bundle.tailscale
        (import ../development/groups/studio/peekaboo.nix { inherit pkgs; })
        (import ../development/groups/studio/nsight-systems.nix { inherit pkgs; })
      ] ++ lib.optionals (pkgs.stdenv.hostPlatform.system == "aarch64-darwin")
        (import ./macos/managed-apps/portfolio.nix { inherit pkgs unityChannel; }).packages)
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
  }) // lib.optionalAttrs workstation complete.files // lib.optionalAttrs (!linux && claudeDesktop) {
    ".config/setup/templates/claude-desktop-settings.json" =
      builtins.toJSON (import ./macos/claude-desktop.nix) + "\n";
  };
  homeManager = if workstation then complete.homeManager else {};
  systemModule = if workstation then complete.systemModule else {};
  darwinDefaults = let
    base = import ./darwin.nix { inherit sections finderList; };
    selected = (lib.optionalAttrs (releaseShortcuts != []) {
      "com.apple.symbolichotkeys".AppleSymbolicHotKeys = import ./macos/symbolic.nix releaseShortcuts;
    }) // lib.optionalAttrs (rexFirst || nativeRex) (import ./macos/rex-preferences.nix {
      inherit pkgs;
      theme = style;
      layoutOnly = !nativeRex;
      fontPointSize = rexFontPointSize;
    }).domains;
  in if linux then base else lib.recursiveUpdate (lib.recursiveUpdate base apps.darwinDefaults)
    { CustomUserPreferences = selected; };
}
