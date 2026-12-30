let
  profile = import ./rex-preferences.nix { pkgs = {}; theme.mono = "Example Mono"; };
  prefs = profile.domains."com.superlogical.rex";
in
assert profile.files == {};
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
