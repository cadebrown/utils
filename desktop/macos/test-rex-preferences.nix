let
  profile = import ./rex-preferences.nix { pkgs = {}; theme.mono = "Example Mono"; };
  prefs = profile.domains."com.superlogical.rex";
  layout = (import ./rex-preferences.nix {
    pkgs = {}; theme = {}; layoutOnly = true;
  }).domains."com.superlogical.rex";
in
assert profile.files == {};
assert layout == {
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
assert builtins.intersectAttrs layout prefs == layout;
assert !(layout ? "rex.client.remoteControl");
assert prefs."rex.client.remoteControl";
assert builtins.attrNames profile.domains == [ "com.superlogical.rex" ];
assert prefs."Workspace.terminalFontName" == "Example Mono";
assert prefs."Workspace.terminalFontPointSize" == 14.0;
assert prefs."Workspace.terminalOptionKeyBehavior" == "leftActsAsAlt";
assert prefs."Workspace.playsProgramActivitySounds" == false;
assert prefs."Workspace.quickTerminalDisplay" == "withActiveWindow";
assert prefs."Workspace.quickTerminalPin" == "top";
assert prefs."Workspace.quickTerminalPinHeightPercent" == 100;
assert prefs."Workspace.quickTerminalStyle" == "custom";
assert prefs."Workspace.quickTerminalPaneDensity" == "compact";
assert !prefs."Workspace.quickTerminalHidesOnFocusLoss";
assert prefs."Workspace.quickTerminalTransparencyPercent" == 10;
assert (import ./rex-preferences.nix { pkgs = {}; theme = { mono = "Mono"; opacity = 0.8; }; })
  .domains."com.superlogical.rex"."Workspace.quickTerminalTransparencyPercent" == 20;
assert !(prefs ? "QuickTerminal.session.v1");
assert !(prefs ? "QuickTerminal.frames.v1");
assert !(prefs ? "RexSync.servers");
assert !(prefs ? "Workspace.quickTerminalHostID");
true
