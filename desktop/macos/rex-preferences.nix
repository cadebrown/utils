# Native Rex 1.0.2 user defaults. The caller decides whether to adopt them.
{ pkgs, theme }:
{
  domains."com.superlogical.rex" = {
    "rex.client.remoteControl" = true;
    "rex.developer-mode-enabled" = true;
    "rex.agents.names-sessions" = true;
    "Workspace.appearance" = "dark";
    "Workspace.quickTerminalDisplay" = "withActiveWindow";
    "Workspace.quickTerminalHidesOnFocusLoss" = false;
    "Workspace.quickTerminalPaneDensity" = "compact";
    "Workspace.quickTerminalPin" = "top";
    "Workspace.quickTerminalPinHeightPercent" = 100;
    "Workspace.quickTerminalStyle" = "custom";
    "Workspace.quickTerminalTransparencyPercent" = builtins.floor (100.5 - 100 * (theme.opacity or 0.9));
    "Workspace.terminalFontName" = theme.mono;
    "Workspace.terminalFontPointSize" = 14.0;
    "Workspace.terminalOptionKeyBehavior" = "leftActsAsAlt";
    "Workspace.terminalCopyOnSelect" = true;
    "Workspace.tabStyle" = "vertical";
    "Workspace.sidebarPosition" = "left";
    "Workspace.paneDensity" = "compact";
    "Workspace.inactivePaneContentOpacity" = 1.0;
    "Workspace.showsActivePaneBorder" = true;
    "Workspace.activePaneBorderTransition" = "off";
    "Workspace.playsProgramActivitySounds" = false;
    "Workspace.showsProgramActivityNotifications" = true;
    "Workspace.showsProgramActivityDockBadge" = true;
    "Workspace.experiments.usesNewQuickSwitcher" = true;
    "Workspace.experiments.isAdvancedAppearanceEnabled" = true;
  };
  files = {};
}
