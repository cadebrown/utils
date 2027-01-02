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
  coverage = excludedFiles: build {
    inherit excludedFiles;
    versions = lib.genAttrs [
      "gradle" "ccache" "lld" "ty" "clang-tools" "flint" "chatgpt" "jq" "just"
      "consumer-specific" "untouched" "firefox-bin" "new-variant" "unknown.dev"
    ] (_: "1");
    generatedFiles = {
      ".config/setup/toolchains/llvm.cmake" = "--ld-path=/example/bin/ld64.lld";
      ".config/setup/toolchains/apple.cmake" = "no compiler cache";
      ".config/agents/lsp/servers.json" = builtins.toJSON {
        clangd.command = "/example/bin/clangd";
        ty.command = "ty";
      };
    };
    integrations.firefox-bin = [ "browser profile" ];
    settings = {
      gradle = import ./package-settings-gradle.nix { parallel = false; };
      consumer-specific.ownership = "project";
      new-variant.manual = [ "Review locally." ];
    };
  };
  complete = coverage [];
  narrow = coverage [ ".config/agents/lsp/servers.json" ".config/setup/toolchains/llvm.cmake" ];
  classes = complete.ownership.packages;
  owners = build {
    versions = lib.genAttrs [
      "CopyQ" "gecode" "rg-future" "libnotify" "rclone" "agent-browser" "mlir-tools-999"
      "clang22-tools" "clang29-tools" "ffmpeg-full" "perfetto.tools" "workerd-from-wrangler"
      "workstation-capture" "mpv-with-scripts" "lld" "python3" "awscli2" "kubectl"
      "cloudflared" "wolfram-local-mcp" "mosh" "stern" "mas" "blender" "rtk" "nodejs"
    ] (_: "1");
    generatedFiles = {
      ".config/setup/templates/hammerspoon-init.lua" = "-- synthetic";
      ".config/setup/toolchains/llvm.cmake" = "--ld-path=/example/bin/ld64.lld";
    };
    integrations.mpv-with-scripts = [ "home module" ];
    settings = {
      rtk.ownership = "review";
      nodejs.ownership = "command";
      awscli2.ownership = "command";
      blender.files.".config/example/selection" = "local choice";
    };
  };
  selected = owners.ownership.packages;
  notes = owners.ownership.reasons;
in
assert selected.CopyQ == "native" && selected."perfetto.tools" == "command";
assert selected.gecode == "library" && selected.libnotify == "library";
assert selected.workerd-from-wrangler == "library";
assert selected.agent-browser == "project" && selected.python3 == "project";
assert selected.clang22-tools == "project" && selected.clang29-tools == "review";
assert selected.rg-future == "review" && selected.mlir-tools-999 == "review";
assert selected.rtk == "review" && selected.nodejs == "command";
assert notes.rtk == owners.ownership.explain.review;
assert selected.lld == "declared" && selected.blender == "declared";
assert selected.workstation-capture == "declared" && selected.mpv-with-scripts == "integration";
assert notes.blender == owners.ownership.explain.declared;
assert builtins.all (id:
  selected.${id} == "manual" && owners.manifest.packages.${id}.manual != []
  && owners.manifest.packages.${id}.files == [] && owners.manifest.packages.${id}.environment == []
) [ "awscli2" "kubectl" "cloudflared" "wolfram-local-mcp" "mosh" "stern" "mas" ];
assert builtins.attrNames notes == builtins.attrNames selected;
assert lib.hasInfix "session" notes.CopyQ;
assert lib.hasInfix "trace" notes."perfetto.tools";
assert !(lib.hasInfix "local choice" (builtins.toJSON owners.ownership));
assert classes.gradle == "declared";
assert complete.files.".gradle/gradle.properties" == ''
  org.gradle.caching=true
  org.gradle.daemon=true
  org.gradle.parallel=false
'';
assert !(builtins.tryEval (import ./package-settings-gradle.nix { parallel = 1; })).success;
assert complete.manifest.packages.ccache.files == [];
assert complete.manifest.packages.lld.files == [ ".config/setup/toolchains/llvm.cmake" ];
assert narrow.manifest.packages.lld.files == [];
assert complete.manifest.packages.clang-tools.integrations == [ "Language server route clangd" ];
assert narrow.manifest.packages.clang-tools.integrations == [];
assert classes.ty == "integration" && classes.firefox-bin == "integration";
assert classes.flint == "library" && classes.chatgpt == "native";
assert classes.jq == "command" && classes.just == "project";
assert classes.consumer-specific == "project" && classes.untouched == "review";
assert classes."unknown.dev" == "review" && classes.new-variant == "manual";
assert builtins.attrNames classes == builtins.attrNames complete.manifest.packages;
assert builtins.foldl' builtins.add 0 (builtins.attrValues complete.ownership.counts)
  == builtins.length (builtins.attrNames classes);
assert !(complete.manifest.packages.consumer-specific ? ownership);
assert !(lib.hasInfix "Review locally." complete.files.".config/setup/package-ownership.json");
assert builtins.fromJSON sample.files.".config/setup/package-ownership.json" ==
  import ./package-settings-ownership.nix { manifest = sample.packageSettingsManifest; };
assert rejected { demo.ownership = "declared"; };
assert rejected { demo.ownership = "unrecognized"; };
assert rejected { demo.ownership = true; };
assert rejected { demo.files.".config/setup/package-ownership.json" = "override"; };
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
