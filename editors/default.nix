{ pkgs, theme ? {}, acceleration ? "cpu", workstation ? false, trusted ? false,
  autoApproveTools ? false, remotePlatforms ? {}, extensionMode ? "catalog",
  withOnePassword ? false, sharedSettings ? {}, settingsByEditor ? {},
  forkExtensions ? {}, ...
}@args:
let
  inherit (pkgs) lib;
  native = import ../development/llvm.nix { inherit pkgs; };
  inherit (native) llvm;
  clangdPath = "${native.clangTools}/bin/clangd";
  clangdFlags = [ "--background-index" "--clang-tidy" ];
  lldbLibrary = "${llvm.lldb}/lib/liblldb${pkgs.stdenv.hostPlatform.extensions.sharedLibrary}";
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
  forks = [ "cursor" "antigravity" ];
  # Keep settings files declarative without opening a second route around
  # the explicit trust, approval and update policies. Also check language
  # scopes and nested objects, e.g. [python].security.workspace.trust.enabled.
  protected = key:
    lib.any (prefix: key == prefix || lib.hasPrefix "${prefix}." key) [
      "security.workspace.trust" "extensions.supportUntrustedWorkspaces" "window.openFilesInNewWindow"
      "update" "extensions.autoUpdate" "extensions.autoCheckUpdates"
    ] || builtins.match "chat[.]tools[.].*[Aa]pprov.*" key != null;
  validSettings = attrs:
    let
      check = prefix: value:
        if builtins.isAttrs value then
          !(value ? __toString) && !lib.isDerivation value &&
          lib.all (name:
            let key = prefix + name;
            in name != "" && !protected key &&
               check (if lib.hasPrefix "[" name then "" else "${key}.") value.${name}
          ) (builtins.attrNames value)
        else if builtins.isList value then lib.all (check "") value
        else builtins.elem (builtins.typeOf value) [ "bool" "float" "int" "null" "string" ];
    in builtins.isAttrs attrs && check "" attrs;
  forkIds = lib.mapAttrs (_: ids: lib.sort builtins.lessThan (map lib.toLower ids)) forkExtensions;
  codeIds = map (row: row.id) extensions;
  historyId = "donjayamanne.githistory";
  ltexId = "ltex-plus.vscode-ltex-plus";
  withLtex = workstation && lib.any (builtins.elem ltexId) ([ codeIds ] ++ builtins.attrValues forkIds);
  requirements = lib.mapAttrs' (name: ids: lib.nameValuePair
    "${template}/${name}-extension-requirements.json" (json ids)) forkIds;
  shared = {
    "update.mode" = "none";
    "extensions.autoCheckUpdates" = false;
    "extensions.autoUpdate" = false;
    "window.autoDetectColorScheme" = false;
    "editor.fontFamily" = "'${style.mono}', 'Symbols Nerd Font Mono', monospace";
    "editor.fontSize" = 14;
    "editor.wordWrap" = "on";
    "editor.inlineSuggest.enabled" = true;
    "editor.suggestSelection" = "first";
    "window.zoomLevel" = 1;
    "workbench.startupEditor" = "newUntitledFile";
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
  } // lib.optionalAttrs workstation {
    "editor.accessibilitySupport" = "auto";
    "editor.bracketPairColorization.enabled" = true;
    "editor.guides.bracketPairs" = "active";
    "editor.stickyScroll.enabled" = true;
    "editor.linkedEditing" = true;
    "editor.renderWhitespace" = "selection";
    "editor.formatOnPaste" = false;
    "editor.formatOnSave" = false;
    "editor.gotoLocation.multipleDefinitions" = "gotoAndPeek";
    "editor.minimap.enabled" = false;
    "editor.unicodeHighlight.invisibleCharacters" = true;
    "editor.showUnused" = true;
    "breadcrumbs.enabled" = true;
    "explorer.confirmDragAndDrop" = false;
    "explorer.confirmDelete" = true;
    "files.enableTrash" = true;
    "files.trimFinalNewlines" = true;
    "git.autofetch" = false;
    "git.openRepositoryInParentFolders" = "prompt";
    "diffEditor.renderSideBySide" = true;
    "diffEditor.ignoreTrimWhitespace" = false;
    "terminal.integrated.scrollback" = 50000;
    "terminal.integrated.shellIntegration.enabled" = true;
    "workbench.localHistory.enabled" = true;
  };
  # Cursor uses its own composer instead of the upstream chat widget.
  builtInChat = {
    "chat.editor.wordWrap" = "on";
    "chat.fontSize" = 14;
    "workbench.editor.empty.hint" = "hidden";
  };
  cpp = {
    "editor.defaultFormatter" = "llvm-vs-code-extensions.vscode-clangd";
    "editor.inlayHints.enabled" = "on";
    "editor.semanticHighlighting.enabled" = true;
    "editor.suggest.insertMode" = "replace";
    "editor.wordBasedSuggestions" = "off";
  };
  approval = lib.optionalAttrs autoApproveTools { "chat.tools.global.autoApprove" = true; };
  # VS Code owns a selected extension set. Forks only opt in to features
  # whose providers they manage separately. Never point at another store.
  integrations = ids:
    let
      has = id: builtins.elem id ids;
      trustedOnly = builtins.filter has [ historyId ltexId ];
      clangd = has "llvm-vs-code-extensions.vscode-clangd";
      mlir = has "llvm-vs-code-extensions.vscode-mlir";
      environments = has "ms-python.vscode-python-envs";
      yaml = has "redhat.vscode-yaml";
    in lib.optionalAttrs (trustedOnly != []) {
      "extensions.supportUntrustedWorkspaces" = lib.genAttrs trustedOnly (_: { supported = false; });
    } // lib.optionalAttrs (has historyId) {
      "gitHistory.sideBySide" = true;
    } // lib.optionalAttrs (withLtex && has ltexId) {
      # LTeX+ expects the server root. An empty path triggers an extension-owned download.
      "ltex.ltex-ls.path" = "${pkgs.ltex-ls-plus}";
      "ltex.languageToolHttpServerUri" = "";
    } // lib.optionalAttrs (has "enkia.tokyo-night") {
      "workbench.preferredDarkColorTheme" = style.vscode;
      "workbench.colorTheme" = style.vscode;
    } // lib.optionalAttrs clangd {
      "clangd.path" = if workstation then clangdPath else "clangd";
      "clangd.checkUpdates" = false;
      # The Nix wrapper is an executable. Launch it directly without a shell.
      "clangd.useScriptAsExecutable" = false;
      "clangd.arguments" = clangdFlags;
      "C_Cpp.intelliSenseEngine" = "disabled";
      "[c]" = cpp;
      "[cpp]" = cpp;
      "[cuda-cpp]" = cpp;
      "[objective-c]" = cpp;
      "[objective-cpp]" = cpp;
    } // lib.optionalAttrs (clangd && has "ms-vscode.cpptools") {
      # PlatformIO needs this extension. Only clangd provides analysis and formatting.
      "C_Cpp.codeAnalysis.clangTidy.enabled" = false;
      "C_Cpp.formatting" = "disabled";
      "C_Cpp.loggingLevel" = "Error";
    } // lib.optionalAttrs (workstation && has "vadimcn.vscode-lldb") {
      "lldb.library" = lldbLibrary;
    } // lib.optionalAttrs (workstation && mlir) {
      # This extension resolves relative names against the workspace, not PATH.
      "mlir.server_path" = "${pkgs.llvmPackages.mlir}/bin/mlir-lsp-server";
      "mlir.pdll_server_path" = "${pkgs.llvmPackages.mlir}/bin/mlir-pdll-lsp-server";
      "mlir.tablegen_server_path" = "${pkgs.llvmPackages.mlir}/bin/tblgen-lsp-server";
    } // lib.optionalAttrs (has "astral-sh.ty") {
      "python.languageServer" = "None";
      "ty.importStrategy" = "fromEnvironment";
      "ty.disableLanguageServices" = false;
      "ty.completions.autoImport" = true;
    } // lib.optionalAttrs environments {
      "python-envs.terminal.autoActivationType" = "off";
      "python-envs.alwaysUseUv" = true;
    } // lib.optionalAttrs (has "ms-python.python" && !environments) {
      "python.terminal.activateEnvironment" = false;
    } // lib.optionalAttrs (has "charliermarsh.ruff") {
      "ruff.enable" = true;
      "ruff.importStrategy" = "fromEnvironment";
      "[python]" = {
        "editor.defaultFormatter" = "charliermarsh.ruff";
        "editor.codeActionsOnSave"."source.organizeImports.ruff" = "explicit";
      };
    } // lib.optionalAttrs (has "astro-build.astro-vscode") {
      "astro.content-intellisense" = true;
    } // lib.optionalAttrs (has "unifiedjs.vscode-mdx") {
      "[mdx]"."editor.defaultFormatter" = "unifiedjs.vscode-mdx";
    } // lib.optionalAttrs (has "anthropic.claude-code") {
      "claudeCode.preferredLocation" = "sidebar";
    } // lib.optionalAttrs yaml {
      "[yaml]"."editor.defaultFormatter" = "redhat.vscode-yaml";
      "[dockercompose]" = {
        "editor.defaultFormatter" = "redhat.vscode-yaml";
        "editor.autoIndent" = "advanced";
        "editor.insertSpaces" = true;
        "editor.tabSize" = 2;
        "editor.quickSuggestions" = { comments = false; other = true; strings = true; };
      };
    } // lib.optionalAttrs (yaml && has "github.vscode-github-actions") {
      "[github-actions-workflow]"."editor.defaultFormatter" = "redhat.vscode-yaml";
    } // lib.optionalAttrs (has "ms-vscode.cmake-tools") {
      "cmake.configureOnOpen" = false;
      "cmake.configureOnEdit" = false;
      "cmake.automaticReconfigure" = false;
      "cmake.skipConfigureIfCachePresent" = true;
      "cmake.pinnedCommands" = [ "workbench.action.tasks.configureTaskRunner" "workbench.action.tasks.runTask" ];
    } // lib.optionalAttrs (workstation && has "ms-vscode.cmake-tools") {
      "cmake.cmakePath" = "${pkgs.cmake}/bin/cmake";
      "cmake.ctestPath" = "${pkgs.cmake}/bin/ctest";
      "cmake.useCMakePresets" = "auto";
      "cmake.preferredGenerators" = [ "Ninja" ];
      "cmake.configureArgs" = [];
      "cmake.configureSettings".CMAKE_EXPORT_COMPILE_COMMANDS = true;
      "cmake.environment" = { inherit (native.paths) CC CXX; };
    } // lib.optionalAttrs (has "leanprover.lean4") {
      "lean4.alwaysAskBeforeInstallingLeanVersions" = true;
    } // lib.optionalAttrs (has "rust-lang.rust-analyzer") {
      "rust-analyzer.server.path" = "rust-analyzer";
    } // lib.optionalAttrs (has "platformio.platformio-ide") {
      "platformio-ide.useBuiltinPIOCore" = false;
      "platformio-ide.useBuiltinPython" = false;
      "platformio-ide.customPATH" = "${pkgs.platformio}/bin";
      "platformio-ide.autoRebuildAutocompleteIndex" = false;
    } // lib.optionalAttrs (has "james-yu.latex-workshop") {
      "latex-workshop.latex.autoBuild.run" = "never";
    } // lib.optionalAttrs (has "jnoortheen.nix-ide") {
      "nix.enableLanguageServer" = true;
      "nix.serverPath" = "nixd";
      "nix.serverSettings".nixd.formatting.command = [ "nixfmt" ];
    } // {
      # TypeScript is built in. Only select other providers' language IDs
      # after the user selects those providers.
      "files.associations" = {
        "*.ts" = "typescript";
        "*.tsx" = "typescriptreact";
      } // lib.optionalAttrs clangd {
        "*.h" = "cpp";
        "*.cu" = "cuda-cpp";
        "*.cuh" = "cuda-cpp";
      } // lib.optionalAttrs (has "leanprover.lean4") {
        "*.lean" = "lean4";
      } // lib.optionalAttrs mlir {
        "*.mlir" = "mlir";
        "*.td" = "tablegen";
      };
    };
  settings = name: defaults:
    let
      ids = if name == "vscode" then codeIds else forkIds.${name} or [];
      preset = shared // integrations ids // defaults;
    in json (lib.recursiveUpdate (lib.recursiveUpdate preset sharedSettings) (settingsByEditor.${name} or {}));
  code = builtInChat // approval // lib.optionalAttrs
    (remotePlatforms != {} && builtins.elem "ms-vscode-remote.remote-ssh" codeIds) {
    "remote.SSH.remotePlatform" = remotePlatforms;
    "remote.SSH.useLocalServer" = true;
    "remote.SSH.showLoginTerminal" = false;
    "remote.SSH.defaultExtensions" = lib.optional (builtins.elem "leanprover.lean4" codeIds) "leanprover.lean4";
  } // {
    # The pinned Code schema uses strings. The two forks still accept booleans.
    "extensions.autoUpdate" = "off";
    "workbench.editorAssociations"."*.mp4" = "vscode.videoPreview";
  } // lib.optionalAttrs (workstation && trusted) {
    "inlineChat.notebookAgent" = true;
    "github.copilot.enable" = { "*" = true; yaml = false; };
    "github.copilot.nextEditSuggestions.enabled" = true;
  };
in
assert lib.assertMsg (validSettings sharedSettings)
  "sharedSettings must contain JSON settings without trust, approval or update overrides";
assert lib.assertMsg (builtins.isAttrs settingsByEditor && lib.all (name:
  (name == "vscode" || (workstation && builtins.elem name forks)) && validSettings settingsByEditor.${name}
) (builtins.attrNames settingsByEditor))
  "settingsByEditor requires enabled editor names and JSON settings without trust, approval or update overrides";
assert lib.assertMsg (builtins.isAttrs forkExtensions && lib.all (name:
  let ids = forkExtensions.${name}; in
  workstation && builtins.elem name forks && builtins.isList ids &&
  lib.all (id: builtins.isString id && builtins.match "[A-Za-z0-9_-]+[.][A-Za-z0-9_-]+" id != null) ids &&
  lib.unique (forkIds.${name}) == forkIds.${name}
) (builtins.attrNames forkExtensions))
  "forkExtensions requires unique publisher.name IDs for enabled forks";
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
    ++ lib.optional withLtex pkgs.ltex-ls-plus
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
    '' + lib.optionalString workstation ''

      [language-server.clangd]
      command = "${clangdPath}"
      args = ${builtins.toJSON clangdFlags}
    '' + lib.optionalString workstation (lib.concatMapStrings (name: ''

      [[language]]
      name = "${name}"
      language-servers = ["clangd"]
      [language.debugger]
      name = "lldb-dap"
      transport = "stdio"
      command = "${llvm.lldb}/bin/lldb-dap"

      [[language.debugger.templates]]
      name = "Launch program"
      request = "launch"
      completion = [{ name = "Executable", completion = "filename" }]
      args = { program = "{0}", stopOnEntry = false }

      [[language.debugger.templates]]
      name = "Attach to process"
      request = "attach"
      completion = ["pid"]
      args = { pid = "{0}" }
    '') [ "c" "cpp" ]);
    "${template}/vscode-settings.json" = settings "vscode" code;
    "${template}/vscode-extensions.json" =
      json (if extensionMode == "catalog" then extensions else pinned.manifest);
  } // requirements // lib.optionalAttrs workstation {
    "${template}/cursor-settings.json" = settings "cursor" {
      "cursor.composer.queueMessageDefaultBehavior" = "steer";
      "cursor.composer.queueManualSendBehavior2" = "steer";
      "cursor.composer.shouldChimeAfterChatFinishes" = true;
      "cursor.composer.codeBlockWordWrap" = true;
      "cursor.composer.conversationDensity" = "compact-ungrouped";
      "cursor.cpp.disabledLanguages" = [ "yaml" ];
    };
    "${template}/antigravity-settings.json" = settings "antigravity" (builtInChat // approval);
    "${template}/zed-settings.json" = json ({
      ui_font_family = style.font;
      buffer_font_family = style.mono;
      buffer_font_size = 14;
      auto_update = false;
      telemetry = { diagnostics = false; metrics = false; };
      auto_install_extensions = { lean4 = true; "tokyo-night" = true; };
      theme = style.zed;
      languages."Lean 4".semantic_tokens = "combined";
      languages."C".language_servers = [ "clangd" ];
      languages."C++".language_servers = [ "clangd" ];
      languages.Python.language_servers = [ "ty" "ruff" ];
      lsp.clangd.binary = { path = clangdPath; arguments = clangdFlags; };
      lsp.ty.binary.path = "${pkgs.ty}/bin/ty";
      lsp.ruff.binary.path = "${pkgs.ruff}/bin/ruff";
      terminal = { font_family = style.mono; shell.program = "${pkgs.zsh}/bin/zsh"; };
    } // lib.optionalAttrs autoApproveTools {
      agent.tool_permissions.default = "allow";
    } // lib.optionalAttrs (remotePlatforms != {}) {
      ssh_connections = map (host: { inherit host; }) (builtins.attrNames remotePlatforms);
    });
  };
}
