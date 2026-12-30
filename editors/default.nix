{ pkgs, theme ? {}, acceleration ? "cpu", workstation ? false, ...
}@args:
let
  inherit (pkgs) lib;
  untrustedFiles = args.untrustedFiles or "newWindow";
  style = import ../desktop/theme.nix theme;
  catalog = builtins.fromJSON (builtins.readFile ./extensions.json);
  groups = args.groups or (lib.unique (map (row: row.group) catalog));
  excluded = args.exclude or [];
  extensions = builtins.filter (row: builtins.elem row.group groups
    && !(builtins.elem row.id excluded) && (row.group != "CUDA" || acceleration == "cuda")) catalog;
  template = ".config/setup/templates";
  json = value: builtins.toJSON value + "\n";
  shared = {
    "editor.fontFamily" = "'${style.mono}', 'Symbols Nerd Font Mono', monospace";
    "editor.fontSize" = 14;
    "editor.wordWrap" = "on";
    "editor.inlineSuggest.enabled" = true;
    "editor.rulers" = [ 100 ];
    "explorer.compactFolders" = false;
    "workbench.tree.indent" = 16;
    "workbench.editor.revealIfOpen" = true;
    "files.autoSave" = "afterDelay";
    "files.insertFinalNewline" = true;
    "files.trimTrailingWhitespace" = true;
    "[markdown]"."files.trimTrailingWhitespace" = false;
    "files.watcherExclude"."**/.lake/**" = true;
    "telemetry.telemetryLevel" = "off";
    "security.workspace.trust.enabled" = true;
    "security.workspace.trust.untrustedFiles" = untrustedFiles;
    "window.openFilesInNewWindow" = if untrustedFiles == "open" then "off" else "default";
    "terminal.integrated.fontFamily" = style.mono;
    "terminal.integrated.defaultProfile.osx" = "zsh";
    "terminal.integrated.defaultProfile.linux" = "zsh";
  };
  code = shared // {
    "update.mode" = "none";
    "extensions.autoUpdate" = false;
    "workbench.colorTheme" = style.vscode;
    "lean4.alwaysAskBeforeInstallingLeanVersions" = true;
    "python.languageServer" = "None";
    "ruff.importStrategy" = "fromEnvironment";
    "[python]" = {
      "editor.defaultFormatter" = "charliermarsh.ruff";
      "editor.codeActionsOnSave"."source.organizeImports.ruff" = "explicit";
    };
    "rust-analyzer.server.path" = "rust-analyzer";
    "clangd.path" = "clangd";
    "C_Cpp.intelliSenseEngine" = "disabled";
    "cmake.configureOnOpen" = false;
    "latex-workshop.latex.autoBuild.run" = "never";
    "nix.enableLanguageServer" = true;
    "nix.serverPath" = "nixd";
    "nix.serverSettings".nixd.formatting.command = [ "nixfmt" ];
    "files.associations" = {
      "*.ts" = "typescript";
      "*.tsx" = "typescriptreact";
      "*.lean" = "lean4";
      "*.mlir" = "mlir";
      "*.td" = "tablegen";
      "*.cu" = "cuda-cpp";
      "*.cuh" = "cuda-cpp";
    };
  };
in
assert builtins.elem untrustedFiles [ "newWindow" "open" "prompt" ];
assert builtins.all (name: builtins.any (row: row.group == name) catalog) groups;
assert builtins.all (name: builtins.any (row: row.id == name) catalog) excluded;
{
  packages = [ pkgs.helix ] ++ lib.optional pkgs.stdenv.hostPlatform.isDarwin pkgs.duti
    ++ lib.optionals workstation [ pkgs.vscode (import ./openers { inherit pkgs; }).package ];
  files = {
    "${template}/helix.toml" = ''
      theme = "${style.helix}"

      [editor]
      line-number = "relative"
      cursorline = true
      bufferline = "multiple"
      color-modes = true
      rulers = [100]
      end-of-line-diagnostics = "hint"

      [editor.inline-diagnostics]
      cursor-line = "warning"

      [editor.lsp]
      display-inlay-hints = true

      [editor.cursor-shape]
      insert = "bar"
      normal = "block"
      select = "underline"

      [editor.indent-guides]
      render = true

      [editor.file-picker]
      hidden = false

      [editor.statusline]
      right = ["diagnostics", "selections", "position", "file-encoding"]
    '';
    "${template}/helix-languages.toml" = ''
      [language-server.ty]
      command = "ty"
      args = ["server"]

      [language-server.ruff]
      command = "ruff"
      args = ["server"]

      [[language]]
      name = "python"
      language-servers = ["ty", { name = "ruff", only-features = ["diagnostics", "code-action", "format"] }]
      formatter = { command = "ruff", args = ["format", "-"] }

      [[language]]
      name = "nix"
      language-servers = ["nixd"]
      formatter = { command = "nixfmt" }
    '';
    "${template}/vscode-settings.json" = json code;
    "${template}/vscode-extensions.json" = json extensions;
  } // lib.optionalAttrs workstation {
    "${template}/cursor-settings.json" = json shared;
    "${template}/antigravity-settings.json" = json shared;
    "${template}/zed-settings.json" = json {
      ui_font_family = style.font;
      buffer_font_family = style.mono;
      buffer_font_size = 14;
      auto_update = false;
      telemetry = { diagnostics = false; metrics = false; };
      auto_install_extensions = { lean4 = true; "tokyo-night" = true; };
      theme = style.zed;
      languages.Lean.semantic_tokens = "combined";
    };
  };
}
