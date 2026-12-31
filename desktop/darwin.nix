# Pure selection of nix-darwin system.defaults values; never applies them.
{ sections ? [ "baseline" ], finderList ? null }:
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
    # Thaw needs a visible menu bar to arrange status items. Keep this
    # choice separate from the meters so full-screen apps can opt out.
    visible-menu-bar.CustomUserPreferences.NSGlobalDomain = {
      _HIHideMenuBar = false;
      AppleMenuBarVisibleInFullscreen = true;
    };
    menu-tools.CustomUserPreferences = {
      "org.hammerspoon.Hammerspoon" = {
        MJShowDockIconKey = false;
        MJKeepConsoleOnTopKey = false;
        HSUploadCrashData = false;
      };
      "eu.exelban.Stats" = {
        CombinedModules = true;
        CombinedModules_icon = false;
        CombinedModules_spacing = "2";
        dockIcon = false;
        CPU_state = true;
        CPU_widget = "mini";
        GPU_state = true;
        GPU_widget = "mini";
        RAM_state = true;
        RAM_widget = "mini";
        Network_state = true;
        Network_widget = "speed";
        Sensors_state = true;
        Sensors_widget = "sensors";
        Disk_state = true;
        Disk_widget = "speed";
        Battery_state = true;
        Battery_widget = "battery";
        Bluetooth_state = true;
        Bluetooth_widget = "sensors";
        Clock_state = false;
        Remote_state = false;
      };
    };
    desktop-details = {
      dock.tilesize = 48;
      CustomUserPreferences."com.apple.Safari".ShowFullURLInSmartSearchField = true;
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
    quiet-desktop = {
      NSGlobalDomain = {
        AppleIconAppearanceTheme = "RegularAutomatic";
        "com.apple.sound.beep.feedback" = 0;
      };
      dock.wvous-br-corner = 1;
      CustomUserPreferences = {
        NSGlobalDomain = {
          "com.apple.sound.uiaudio.enabled" = 0;
          NSMenuEnableActionImages = false;
          NSQuitAlwaysKeepsWindows = false;
          NSUserKeyEquivalents."Enter Full Screen" = "@~^$f";
        };
        "com.apple.assistant.support"."Assistant Enabled" = false;
        "com.apple.Siri" = { StatusMenuVisible = false; VoiceTriggerUserEnabled = false; };
        "com.apple.dock".no-bouncing = true;
        "com.apple.CrashReporter".DialogType = "none";
        "org.hammerspoon.Hammerspoon".MJShowMenuIconKey = false;
      };
    };
    finder-list.CustomUserPreferences."com.apple.finder" = {
      FXInfoPanesExpanded = { General = true; OpenWith = true; Privileges = true; };
      StandardViewSettings = if finderList != null
        then import ./macos/finder-list.nix finderList
        else { ListViewSettings = {
        sortColumn = "name";
        textSize = 13;
        iconSize = 16;
        showIconPreview = true;
        useRelativeDates = true;
      }; };
    };
    # Preserve each special view's native sorting and non-list preferences.
    finder-locations.CustomUserPreferences."com.apple.finder" =
      let
        regular = (import ./macos/finder-list.nix finderList).ExtendedListViewSettingsV2;
        list = builtins.removeAttrs regular [ "sortColumn" "viewOptionsVersion" ];
        nested = name: { inherit name; value.ExtendedListViewSettingsV2 = list; };
      in
      assert finderList != null || throw "finder-locations requires a finderList column map";
      builtins.listToAttrs (map nested [
        "ComputerViewSettings" "NetworkViewSettings" "PackageViewSettings"
        "SearchRecentsViewSettings" "SearchViewSettings" "TrashViewSettings"
        "FK_StandardViewSettings"
      ]) // {
        FK_DefaultListViewSettingsV2 = list;
        FK_SearchListViewSettingsV2 = list;
      };
    # Global Date & Time preferences are independent of Finder column order.
    iso-short-date.CustomUserPreferences.NSGlobalDomain = {
      AppleICUDateFormatStrings."1" = "y-MM-dd";
      AppleICUForce24HourTime = true;
    };
    web-development.CustomUserPreferences."com.apple.Safari" = {
      IncludeDevelopMenu = true;
      WebKitDeveloperExtrasEnabledPreferenceKey = true;
      "WebKitPreferences.developerExtrasEnabled" = true;
    };
    # Each warning, backup prompt and presentation choice has its own opt-in.
    managed-login.CustomUserPreferences = {
      "com.lwouis.alt-tab-macos".startAtLogin = "false";
      "eu.exelban.Stats".LaunchAtLoginNext = false;
      "org.hammerspoon.Hammerspoon".MJConfigFile = "~/.config/hammerspoon/init.lua";
    };
    # AltTab 11.10.2 stores its toggle values and zero-based choices as strings.
    # Shortcut archives, permission prompts, licensing and exceptions stay local.
    alt-tab-windows.CustomUserPreferences."com.lwouis.alt-tab-macos" = {
      appearanceStyle = "0";  # thumbnails
      appearanceSize = "1";   # medium remains available without Pro
      appearanceTheme = "1";  # dark
      showTitles = "2";       # application and window title
      titleTruncation = "1";  # keep both ends of long paths
      showOnScreen = "0";     # active display
      windowDisplayDelay = "0";
      fadeOutAnimation = "false";
      previewFadeInAnimation = "false";
      previewFocusedWindow = "false";
      hideThumbnails = "false";
      hideStatusIcons = "false";
      captureWindowsInBackground = "true";
      # Only the primary shortcut. Other shortcut profiles are user-owned.
      appsToShow = "0";
      screensToShow = "0";
      spacesToShow = "0";
      showMinimizedWindows = "2";
      showHiddenWindows = "2";
      showFullscreenWindows = "0";
      showWindowlessApps = "1";
      windowOrder = "0";       # recently focused
      showAppsOrWindows = "1"; # individual windows
      showTabsAsWindows = "0";
      shortcutStyle = "0";     # focus on release
      arrowKeysEnabled = "true";
      mouseHoverEnabled = "false";
      cursorFollowFocus = "0";
      updatePolicy = "0";      # manual
    };
    # The hyphenated key controls app releases, not sensor polling.
    # Stats defaults to silent updating if it cannot read an interval name.
    stats-refresh.CustomUserPreferences."eu.exelban.Stats"."update-interval" = "Never";
    quiet-backup-prompts.CustomUserPreferences."com.apple.TimeMachine".DoNotOfferNewDisksForBackup = true;
    finder-no-icloud-warning.CustomUserPreferences."com.apple.finder".FXEnableRemoveFromICloudDriveWarning = false;
    opaque-menus.universalaccess.reduceTransparency = true;
    short-screenshot-name.CustomUserPreferences."com.apple.screencapture".name = "shot";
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
