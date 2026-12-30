# Pure selection of nix-darwin system.defaults values; never applies them.
{ sections ? [ "baseline" ] }:
let
  choices = {
    baseline = {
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
    # Keep cosmetic choices separate from login agents, accessibility grants,
    # backup policy and destructive-action warnings.
    navigation = {
      NSGlobalDomain = {
        "com.apple.springing.delay" = 0.2;
        NSStatusItemSpacing = 8;
        NSStatusItemSelectionPadding = 6;
      };
      menuExtraClock.ShowDate = 0;
      CustomUserPreferences = {
        NSGlobalDomain = {
          NSToolbarTitleViewRolloverDelay = 0.0;
          NSBrowserColumnAnimationSpeedMultiplier = 0.0;
          NSDocumentRevisionsWindowTransformAnimation = false;
          QLPanelAnimationDuration = 0.0;
          NSAutomaticTextCompletionEnabled = false;
          WebAutomaticSpellingCorrectionEnabled = false;
        };
        "com.apple.finder" = { DisableAllAnimations = true; ShowRecentTags = false; };
        "com.apple.desktopservices" = { DSDontWriteNetworkStores = true; DSDontWriteUSBStores = true; };
        "com.apple.ActivityMonitor".UpdatePeriod = 2;
      };
    };
    editor-tools.CustomUserPreferences = {
      "com.apple.TextEdit" = { RichText = false; PlainTextEncoding = 4; PlainTextEncodingForWrite = 4; };
      "com.apple.dt.Xcode" = {
        ShowBuildOperationDuration = true;
        IDEIndexerActivityShowNumericProgress = true;
        DVTTextEditorTrimWhitespaceOnlyLines = true;
        DVTTextShowPageGuide = true;
        DVTTextPageGuideLocation = 100;
        IDEFileExtensionDisplayMode = 1;
      };
    };
    menu-tools.CustomUserPreferences = {
      "org.hammerspoon.Hammerspoon" = {
        MJShowDockIconKey = false;
        MJKeepConsoleOnTopKey = false;
        HSUploadCrashData = false;
      };
      "eu.exelban.Stats" = {
        CombinedModules = true;
        dockIcon = false;
        CPU_state = true;
        CPU_widget = "mini";
        GPU_state = true;
        GPU_widget = "mini";
        RAM_state = true;
        RAM_widget = "mini";
        Network_state = true;
        Network_widget = "speed";
        Sensors_state = false;
        Disk_state = false;
        Battery_state = false;
        Bluetooth_state = false;
        Clock_state = false;
        Remote_state = false;
      };
    };
    finder-pathbar.finder.ShowPathbar = true;
    finder-navigation.finder = {
      NewWindowTarget = "Home";
      _FXEnableColumnAutoSizing = true;
    };
    text.NSGlobalDomain.NSAutomaticInlinePredictionEnabled = false;
    windows.NSGlobalDomain = {
      AppleScrollerPagingBehavior = true;
      NSDisableAutomaticTermination = true;
    };
    animation.NSGlobalDomain = {
      NSScrollAnimationEnabled = false;
      NSUseAnimatedFocusRing = false;
    };
    # These change behavior users may depend on; opt in separately.
    finder-hide-desktop.finder.CreateDesktop = false;
    finder-no-trash-warning.CustomUserPreferences."com.apple.finder".WarnOnEmptyTrash = false;
    screenshot-name.CustomUserPreferences."com.apple.screencapture".name = "Screenshot";
  };
  merge = left: right:
    builtins.foldl' (result: key:
      result // { ${key} =
        if builtins.hasAttr key result && builtins.isAttrs result.${key} && builtins.isAttrs right.${key}
        then merge result.${key} right.${key}
        else right.${key}; }) left (builtins.attrNames right);
  select = name:
    if builtins.hasAttr name choices then choices.${name}
    else throw "Unknown macOS defaults section: ${name}";
in
  builtins.foldl' (result: name: merge result (select name)) {} sections
