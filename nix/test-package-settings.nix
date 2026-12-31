{ pkgs }:
let
  inherit (pkgs) lib;
  system = pkgs.stdenv.hostPlatform.system;
  build = attrs: import ./package-settings.nix ({
    inherit lib system;
    versions = { bat = "1"; fzf = "2"; demo = "3"; vscode = "4"; };
    packageGroups = { shell = [ "fzf" "bat" ]; editor = [ "vscode" ]; other = [ "demo" ]; };
    generatedFiles.".config/setup/templates/vscode-settings.json" = "{}";
    sessionVariables.SHELL_VALUE = "existing";
    reservedFiles = [ ".config/other-reserved" ];
  } // attrs);
  fixture = {
    bat.files.".config/bat/config" = "--paging=auto\n";
    fzf.environment.FZF_DEFAULT_OPTS = "--reverse";
    demo.manual = [ "Choose an account locally." ];
  };
  preset = build { settings = fixture; };
  rows = preset.manifest.packages;
  rejected = settings: !(builtins.tryEval (builtins.deepSeq (build { inherit settings; }) true)).success;
  sample = import ./profile.nix {
    inherit pkgs;
    enable = [ "shell" ];
    packageSettings = builtins.removeAttrs fixture [ "demo" ];
  };
  sampleRows = sample.packageSettingsManifest.packages;
  defaults = import ./workstation-defaults.nix {};
  overlaid = lib.recursiveUpdate defaults {
    packageSettings.less.environment.LESS = "-R";
    options.editors.settingsByEditor.cursor."editor.fontSize" = 18;
  };
in
assert rows.bat.files == [ ".config/bat/config" ];
assert rows.fzf.environment == [ "FZF_DEFAULT_OPTS" ];
assert rows.fzf.groups == [ "shell" ];
assert rows.vscode.templates == [ ".config/setup/templates/vscode-settings.json" ];
assert rows.demo.manual == fixture.demo.manual && rows.demo.files == [];
assert preset.environment.SHELL_VALUE == "existing";
assert preset.environment.FZF_DEFAULT_OPTS == "--reverse";
assert !lib.hasInfix "--reverse" (builtins.toJSON rows);
assert !lib.hasInfix "--paging=auto" (builtins.toJSON rows);
assert rejected { absent.manual = []; };
assert rejected { demo.unknown = []; };
assert rejected { demo.environment."NAME=value" = "oops"; };
assert rejected { demo.environment.SHELL_VALUE = "override"; };
assert rejected { demo.files."../.zshrc" = "bad"; };
assert rejected { demo.files."/tmp/example" = "bad"; };
assert rejected { demo.files."a//b" = "bad"; };
assert rejected { demo.files.".config/setup/covered" = ""; };
assert rejected { demo.files.".config/other-reserved/file" = ""; };
assert rejected { demo.files.".zprofile" = ""; };
assert rejected { demo.files.".codex/config.toml" = ""; };
assert rejected { demo.files.".cursor/mcp.json" = ""; };
assert rejected { demo.files.".claude.json" = ""; };
assert rejected { demo.files.".SSH/config" = ""; } == pkgs.stdenv.hostPlatform.isDarwin;
assert rejected { bat.files.".config/BAT/rc" = ""; demo.files.".config/bat/rc" = ""; }
  == pkgs.stdenv.hostPlatform.isDarwin;
assert rejected { demo.files."Library/Application Support/Code/User/settings.json" = ""; };
assert rejected { demo.files."a/b/../c" = ""; };
assert rejected { demo.files."a/b" = true; };
assert rejected { demo.files.".config/setup/templates/vscode-settings.json" = ""; };
assert rejected { demo.files."data/sub" = ""; bat.files.data = ""; };
assert rejected { demo.files."same" = ""; bat.files."same" = ""; };
assert rejected { demo.environment.TEST = "a"; bat.environment.TEST = "b"; };
assert (build { settings = fixture; excludedFiles = [ ".config/bat/config" ]; }).manifest.packages.bat.files == [];
assert sample.sessionVariables.FZF_DEFAULT_OPTS == "--reverse";
assert sample.files.".config/bat/config" == "--paging=auto\n";
assert sampleRows.bat.files == [ ".config/bat/config" ];
assert sampleRows.starship.files == [ ".config/starship.toml" ];
assert sampleRows.fzf.integrations == [ "shell integration" ];
assert builtins.attrNames sampleRows == sample.inventory.tools;
assert builtins.fromJSON sample.files.".config/setup/package-settings.json" == sample.packageSettingsManifest;
assert overlaid.packageSettings.less.environment == { PAGER = "less"; LESS = "-R"; };
assert overlaid.options.editors.settingsByEditor.cursor."editor.fontSize" == 18;
assert overlaid.options.editors.settingsByEditor.cursor."js/ts.updateImportsOnFileMove.enabled" == "always";
assert !(overlaid.options.editors.settingsByEditor.vscode ? "editor.fontSize");
true
