{ pkgs, theme ? {}, acceleration ? "cpu", workstation ? false, trusted ? false,
  autoApproveTools ? false, remotePlatforms ? {}, extensionMode ? "catalog",
  withOnePassword ? false, ...
}@args:
let
  inherit (pkgs) lib;
  untrustedFiles = args.untrustedFiles or "newWindow";
  style = import ../desktop/theme.nix theme;
  catalog = builtins.fromJSON (builtins.readFile ./extensions.json);
  groups = args.groups or (lib.unique (map (row: row.group) catalog));
  excluded = args.exclude or [];
  extensions = builtins.filter (row: builtins.elem row.group groups
    && (row.id != "1password.op-vscode" || withOnePassword)
    && !(builtins.elem row.id excluded) && (row.group != "CUDA" || acceleration == "cuda")) catalog;
  pinned = import ./pinned.nix { inherit pkgs; entries = extensions; };
  extensionDirectory = if extensionMode == "managed" then ".vscode/extensions"
    else ".config/setup/vscode-extensions";
  template = ".config/setup/templates";
  json = value: builtins.toJSON value + "\n";
  shared = {
    "update.mode" = "none";
    "extensions.autoCheckUpdates" = false;
    "extensions.autoUpdate" = false;
    "window.autoDetectColorScheme" = false;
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
  approval = lib.optionalAttrs autoApproveTools { "chat.tools.global.autoApprove" = true; };
  code = shared // approval // lib.optionalAttrs (remotePlatforms != {}) {
    "remote.SSH.remotePlatform" = remotePlatforms;
    "remote.SSH.useLocalServer" = true;
    "remote.SSH.showLoginTerminal" = false;
    "remote.SSH.defaultExtensions" = [ "leanprover.lean4" ];
  } // {
    # The pinned Code schema uses strings. The two forks still accept booleans.
    "extensions.autoUpdate" = "off";
    "workbench.preferredDarkColorTheme" = style.vscode;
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
    "platformio-ide.useBuiltinPIOCore" = false;
    "platformio-ide.useBuiltinPython" = false;
    "platformio-ide.customPATH" = "${pkgs.platformio}/bin";
    "platformio-ide.autoRebuildAutocompleteIndex" = false;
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
assert builtins.elem extensionMode [ "catalog" "staged" "managed" ];
assert extensionMode == "catalog" || workstation;
assert builtins.isBool withOnePassword && (!withOnePassword || extensionMode != "catalog")
  || throw "withOnePassword requires a staged or managed workstation extension set";
assert builtins.isBool autoApproveTools && (!autoApproveTools || trusted);
assert builtins.all (name: builtins.match "[a-zA-Z0-9][a-zA-Z0-9._-]{0,62}" name != null
  && builtins.elem remotePlatforms.${name} [ "linux" "macOS" "windows" ]) (builtins.attrNames remotePlatforms);
assert builtins.elem untrustedFiles [ "newWindow" "open" "prompt" ];
assert builtins.all (name: builtins.any (row: row.group == name) catalog) groups;
assert builtins.all (name: builtins.any (row: row.id == name) catalog) excluded;
{
  sources = lib.optionalAttrs (extensionMode != "catalog") {
    "${extensionDirectory}" = pinned.directory;
  };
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
    "${template}/vscode-extensions.json" =
      json (if extensionMode == "catalog" then extensions else pinned.manifest);
  } // lib.optionalAttrs workstation {
    "${template}/cursor-settings.json" = json (shared // {
      "cursor.composer.queueMessageDefaultBehavior" = "steer";
      "cursor.composer.queueManualSendBehavior2" = "steer";
      "cursor.composer.shouldChimeAfterChatFinishes" = true;
    });
    "${template}/antigravity-settings.json" = json (shared // approval);
    "${template}/zed-settings.json" = json ({
      ui_font_family = style.font;
      buffer_font_family = style.mono;
      buffer_font_size = 14;
      auto_update = false;
      telemetry = { diagnostics = false; metrics = false; };
      auto_install_extensions = { lean4 = true; "tokyo-night" = true; };
      theme = style.zed;
      languages."Lean 4".semantic_tokens = "combined";
      terminal = { font_family = style.mono; shell.program = "${pkgs.zsh}/bin/zsh"; };
    } // lib.optionalAttrs autoApproveTools {
      agent.tool_permissions.default = "allow";
    } // lib.optionalAttrs (remotePlatforms != {}) {
      ssh_connections = map (host: { inherit host; }) (builtins.attrNames remotePlatforms);
    });
  };
}
