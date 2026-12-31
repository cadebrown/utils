# Native Rex 1.0.2 user defaults. The caller decides whether to adopt them.
{ pkgs, theme, layoutOnly ? false }:
let
  # Rex exposes these as Interface → Toolbar, Window and Panes.
  layout = {
    "Workspace.tabStyle" = "vertical";
    "Workspace.sidebarPosition" = "left";
    "Workspace.toolbarBehavior" = "alwaysShow";
    "Workspace.preservesWindowWidthOnSidebarToggle" = true;
    "Workspace.paneDensity" = "compact";
    "Workspace.paneHeaderVisibility" = "always";
    "Workspace.showsPaneHeaders" = true;
    "Workspace.inactivePaneContentOpacity" = 1.0;
    "Workspace.showsActivePaneBorder" = true;
    "Workspace.activePaneBorderTransition" = "off";
  };
in {
  domains."com.superlogical.rex" = layout // (if layoutOnly then {} else {
    "rex.client.remoteControl" = true;
    "rex.developer-mode-enabled" = true;
    "rex.agents.names-sessions" = true;
    "Workspace.appearance" = "dark";
    "Workspace.quickTerminalDisplay" = "withActiveWindow";
    # An inactive full-height panel obscures the app receiving keystrokes.
    "Workspace.quickTerminalHidesOnFocusLoss" = true;
    "Workspace.quickTerminalPaneDensity" = "compact";
    "Workspace.quickTerminalPin" = "top";
    "Workspace.quickTerminalPinHeightPercent" = 100;
    "Workspace.quickTerminalStyle" = "custom";
    "Workspace.quickTerminalTransparencyPercent" = builtins.floor (100.5 - 100 * (theme.opacity or 0.9));
    "Workspace.terminalFontName" = theme.mono;
    "Workspace.terminalFontPointSize" = 14.0;
    "Workspace.terminalOptionKeyBehavior" = "leftActsAsAlt";
    "Workspace.terminalCopyOnSelect" = true;
    "Workspace.playsProgramActivitySounds" = false;
    "Workspace.showsProgramActivityNotifications" = true;
    "Workspace.showsProgramActivityDockBadge" = true;
    "Workspace.experiments.usesNewQuickSwitcher" = true;
    "Workspace.experiments.isAdvancedAppearanceEnabled" = true;
  });
  files = {};
}
