{ pkgs
, clipboardHistory ? false
, sections ? [ "baseline" ]
, macos ? {}
, rexFirst ? false
, interactiveShell ? null
, terminalBundle ? (if macos.ghostty or true then "com.mitchellh.ghostty" else "com.apple.Terminal")
, browserBundle ? "com.apple.Safari"
, ...
}:
let
  linux = pkgs.stdenv.hostPlatform.isLinux;
  shell = import ../shell/interpreter.nix { inherit pkgs; name = interactiveShell; };
  apps = import ./macos (macos // { inherit pkgs interactiveShell; });
  keymap = import ./render.nix { inherit clipboardHistory terminalBundle browserBundle rexFirst; };
in
assert !rexFirst || (macos.ghostty or true) || throw "Rex preset needs the Ghostty fallback";
{
  packages = pkgs.lib.optional (interactiveShell != null) shell.package ++ (if linux then (with pkgs; [
    niri foot fuzzel firefox yazi tmux mako swaylock wireplumber playerctl cliphist wl-clipboard
  ] ++ lib.optional clipboardHistory (writeShellApplication {
    name = "pick-clipboard";
    runtimeInputs = [ cliphist fuzzel coreutils wl-clipboard ];
    text = builtins.readFile ./pick-clipboard;
  }))
  else [ pkgs.omniwm pkgs.terminal-notifier ] ++ apps.packages);
  files = {
    ".config/setup/keys.json" = keymap.guide;
  } // (if linux then {
    ".config/niri/config.kdl" = keymap.niri;
  } // pkgs.lib.optionalAttrs (interactiveShell != null) {
    ".config/foot/foot.ini" = ''
      [main]
      shell=${shell.path} -l
      font=Ubuntu Mono:size=14
      pad=8x8 center
      [scrollback]
      lines=50000
    '';
  } else apps.files // {
    ".config/setup/templates/omniwm-settings.luau" = keymap.omniwm;
  });
  darwinDefaults = pkgs.lib.recursiveUpdate
    (import ./darwin.nix { inherit sections; }) (if linux then {} else apps.darwinDefaults);
}
