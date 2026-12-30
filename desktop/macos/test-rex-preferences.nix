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
assert !(prefs ? "RexSync.servers");
assert !(prefs ? "Workspace.quickTerminalHostID");
true
