{ pkgs, clipboardHistory ? false, ... }:
let
  linux = pkgs.stdenv.hostPlatform.isLinux;
in {
  packages = if linux then [ pkgs.niri pkgs.foot pkgs.fuzzel pkgs.firefox pkgs.yazi pkgs.cliphist pkgs.wl-clipboard pkgs.mako pkgs.swaylock pkgs.wireplumber pkgs.playerctl ] else [ pkgs.omniwm pkgs.terminal-notifier ];
  files = if linux then {
    ".config/niri/config.kdl" = let
      lines = pkgs.lib.splitString "\n" (builtins.readFile ./niri.kdl);
    in pkgs.lib.concatStringsSep "\n" (builtins.filter (line:
      clipboardHistory || !(pkgs.lib.hasInfix "cliphist" line)) lines);
  } else {
    ".config/setup/templates/omniwm-settings.luau" = builtins.readFile ./settings.luau;
    ".hammerspoon/init.lua" = builtins.readFile ./hammerspoon.lua;
  };
  # Opt in through nix-darwin; this function never applies settings itself.
  darwinDefaults = {
    NSGlobalDomain = {
      AppleShowAllExtensions = true;
      ApplePressAndHoldEnabled = false;
      InitialKeyRepeat = 15;
      KeyRepeat = 2;
      NSAutomaticSpellingCorrectionEnabled = false;
      NSAutomaticQuoteSubstitutionEnabled = false;
      NSAutomaticDashSubstitutionEnabled = false;
      NSAutomaticCapitalizationEnabled = false;
      NSAutomaticPeriodSubstitutionEnabled = false;
      NSDocumentSaveNewDocumentsToCloud = false;
      AppleInterfaceStyle = "Dark";
      AppleInterfaceStyleSwitchesAutomatically = false;
      AppleKeyboardUIMode = 3;
      "com.apple.keyboard.fnState" = true;
      NSAutomaticWindowAnimationsEnabled = false;
      NSWindowResizeTime = 0.001;
      NSNavPanelExpandedStateForSaveMode = true;
      NSNavPanelExpandedStateForSaveMode2 = true;
      PMPrintingExpandedStateForPrint = true;
      PMPrintingExpandedStateForPrint2 = true;
      NSWindowShouldDragOnGesture = true;
      AppleShowScrollBars = "Always";
    };
    dock = {
      autohide = true;
      autohide-delay = 0.0;
      autohide-time-modifier = 0.0;
      mru-spaces = false;
      show-recents = false;
      orientation = "right";
      mineffect = "scale";
      minimize-to-application = true;
      launchanim = false;
      expose-group-apps = true;
    };
    finder = {
      AppleShowAllFiles = true;
      ShowPathbar = true;
      ShowStatusBar = true;
      _FXSortFoldersFirst = true;
      FXPreferredViewStyle = "Nlsv";
      FXDefaultSearchScope = "SCcf";
      FXEnableExtensionChangeWarning = false;
      _FXShowPosixPathInTitle = true;
      QuitMenuItem = true;
      FXRemoveOldTrashItems = false;
    };
    spaces.spans-displays = false;
    screencapture = { type = "png"; disable-shadow = true; show-thumbnail = false; };
    menuExtraClock = { ShowDayOfWeek = true; Show24Hour = true; ShowSeconds = true; };
    ActivityMonitor = { OpenMainWindow = true; ShowCategory = 100; SortColumn = "CPUUsage"; SortDirection = 0; IconType = 5; };
    WindowManager = { EnableTilingByEdgeDrag = false; EnableTopTilingByEdgeDrag = false; EnableTilingOptionAccelerator = false; EnableTiledWindowMargins = false; EnableStandardClickToShowDesktop = false; GloballyEnabled = false; };
  };
}
