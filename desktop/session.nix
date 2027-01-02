# Complete, opt-in workstation session. All user-writable preferences remain
# previews until the owner explicitly adopts them with setup settings.
{ pkgs, theme, shell, macos, linuxOptions, clipboard, keymap, historyEnabled }:
let
  inherit (pkgs) lib;
  linux = pkgs.stdenv.hostPlatform.isLinux;
  terminals = import ./terminals.nix { inherit pkgs theme shell; };
  session = import ./linux ({ inherit pkgs theme; } // linuxOptions);
  displays = import ./displays {
    inherit pkgs;
    outputs = map (o: o.name) (linuxOptions.outputs or []);
  };
  history = if !historyEnabled then { packages = []; homeManager = {}; command = null; }
    else import (if linux then ./clipboard/linux else ./clipboard/mac) ({ inherit pkgs; } // clipboard);
  directory = macos.screenshotDirectory or "~/Pictures/Screenshots";
  capture = import ./macos/capture { inherit pkgs directory; };
  adapter = import ./macos/automation {
    inherit pkgs;
    allDisplays = macos.captureAllDisplays or true;
    guardShortcuts = macos.guardShortcuts or true;
    captureCommand = "${builtins.head capture.packages}/bin/workstation-capture";
    clipboardCommand = history.command;
    omniwmctl = "${pkgs.omniwm}/bin/omniwmctl";
  };
  linuxCapture = pkgs.writeShellApplication {
    name = "workstation-capture";
    runtimeInputs = [ pkgs.niri pkgs.coreutils ];
    text = builtins.readFile ./linux/capture;
  };
  systemApps = macos.systemApps or (lib.optionals (macos.managedApps or false)
    (import ./macos/app-origins/system-apps.nix { inherit pkgs; }));
  macPackages = with pkgs; [
    raycast alt-tab-macos linearmouse qlmarkdown syntax-highlight
    (import ./agent-desktop-view { inherit pkgs; })
    (if pkgs.stdenv.hostPlatform.system == "aarch64-darwin" && (macos.signedStats or (macos.managedApps or false))
      then import ./macos/managed-apps/stats.nix { inherit pkgs; }
      else stats)
    (import ./macos/permissions { inherit pkgs systemApps; })
    (import ./macos/app-origins { inherit pkgs systemApps; })
    (if pkgs.stdenv.hostPlatform.system == "aarch64-darwin"
      then import ./macos/managed-apps/firefox.nix { inherit pkgs; }
      else firefox-bin)
  ] ++ lib.optional (macos.thaw or false) (import ./macos/managed-apps/thaw.nix { inherit pkgs; })
    ++ adapter.packages ++ capture.packages;
  linuxPackages = with pkgs; [
    foot fuzzel yazi tmux mako swaylock wireplumber playerctl wl-clipboard ghostty
    niri linuxCapture xdg-utils shared-mime-info
    (import ./linux/agent-desktop.nix { inherit pkgs; })
    (import ./agent-desktop-view { inherit pkgs; })
  ] ++ session.packages ++ displays.packages;
in {
  packages = [ pkgs.google-chrome pkgs.ubuntu-classic pkgs.nerd-fonts.symbols-only ]
    ++ history.packages ++ (if linux then linuxPackages else macPackages);
  files = (import ./keyboard) // (if linux then {
    ".config/foot/foot.ini" = terminals.foot;
    ".config/ghostty/config.ghostty" = terminals.ghostty;
  } else adapter.files // {
    ".config/setup/templates/display-brightness.jq" = builtins.readFile ./macos/finder-display.jq;
    ".config/setup/templates/omniwm-shell.luau" = keymap.shell;
    ".config/setup/templates/omniwm-init.luau" = builtins.replaceStrings
      [ "local capacity = 3" ] [ "local capacity = ${toString (macos.screenCount or 3)}" ]
      (builtins.readFile ./macos/fold.luau);
    ".config/setup/templates/rex-interface.txt" = terminals.rex;
    ".config/setup/templates/desktop-adoption.txt" = ''
      Check old hotkey owners, then review the writable app templates.
      Use Command+Space for Raycast and Left Option+Tab for AltTab. Keep Command+Tab native.
      Reserve F12 for Rex. Hammerspoon routes Command+Shift+3/4/5, leaving Control variants to macOS.
      Check workstation-permissions before relying on capture. Run workstation-app-origins after upgrades.
      Select Chrome as the default web browser. Keep Firefox as the alternative.
      Check the launch agents first. Leave in-app login off for helpers already started by Home Manager.
      Check Accessibility, Automation, Screen Recording, Quick Look extensions and login items separately.
      Keep other clipboard managers disabled to avoid a second history.
    '';
  });
  systemModule = if linux then session.systemModule else { };
  homeManager = if linux then {
    imports = [ session.homeManager displays.homeManager history.homeManager ];
    home.sessionVariables.BROWSER = "google-chrome-stable";
    systemd.user.services.workstation-quick-terminal = {
      Unit = {
        Description = "Ghostty quick terminal";
        PartOf = [ "graphical-session.target" ];
      };
      Service = {
        ExecStart = "${lib.getExe pkgs.ghostty} --gtk-single-instance=true --initial-window=false";
        Restart = "on-failure";
        RestartSec = 3;
      };
      Install.WantedBy = [ "graphical-session.target" ];
    };
  } else { config, lib, ... }: {
    imports = [ history.homeManager capture.homeManager ];
    home.file = lib.mkIf (config.targets.darwin.copyApps.enable
      && builtins.any (package: lib.getName package == "vscode") config.home.packages)
      (import ./macos/finder-action.nix {
        inherit lib;
        inherit (config.targets.darwin.copyApps) directory;
      });
    home.activation.captureDirectory = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
      run mkdir -p -- ${lib.escapeShellArg
        (if lib.hasPrefix "~/" directory then config.home.homeDirectory + lib.removePrefix "~" directory else directory)}
    '';
  };
}
