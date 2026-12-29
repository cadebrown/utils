{ pkgs
, clipboardHistory ? false
, sections ? [ "baseline" ]
, macos ? {}
, terminalBundle ? (if macos.ghostty or true then "com.mitchellh.ghostty" else "com.apple.Terminal")
, browserBundle ? "com.apple.Safari"
, ...
}:
let
  linux = pkgs.stdenv.hostPlatform.isLinux;
  apps = import ./macos (macos // { inherit pkgs; });
  keymap = import ./render.nix { inherit clipboardHistory terminalBundle browserBundle; };
in {
  packages = if linux then (with pkgs; [
    niri foot fuzzel firefox yazi tmux mako swaylock wireplumber playerctl cliphist wl-clipboard
  ] ++ lib.optional clipboardHistory (writeShellApplication {
    name = "pick-clipboard";
    runtimeInputs = [ cliphist fuzzel coreutils wl-clipboard ];
    text = builtins.readFile ./pick-clipboard;
  }))
  else [ pkgs.omniwm pkgs.terminal-notifier ] ++ apps.packages;
  files = {
    ".config/setup/keys.json" = keymap.guide;
  } // (if linux then {
    ".config/niri/config.kdl" = keymap.niri;
  } else apps.files // {
    ".config/setup/templates/omniwm-settings.luau" = keymap.omniwm;
  });
  darwinDefaults = pkgs.lib.recursiveUpdate
    (import ./darwin.nix { inherit sections; }) (if linux then {} else apps.darwinDefaults);
}
