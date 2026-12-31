# Evaluate with a pinned nixpkgs instance for each supported workstation system.
{ pkgs }:
let
  profile = options: import ./. ({ inherit pkgs; workstation = true; extensionMode = "managed"; } // options);
  editor = profile {};
  parse = text: builtins.fromJSON (builtins.unsafeDiscardStringContext text);
  selected = e: parse e.files.".config/setup/templates/vscode-extensions.json";
  manifest = selected editor;
  settings = parse editor.files.".config/setup/templates/vscode-settings.json";
  ids = map (entry: entry.id) manifest;
  onePassword = "1password.op-vscode";
  enabled = profile { withOnePassword = true; };
  matches = builtins.filter (entry: entry.id == onePassword) (selected enabled);
  rendered = e: name: parse e.files.".config/setup/templates/${name}-settings.json";
  clangd = "llvm-vs-code-extensions.vscode-clangd";
  ruff = "charliermarsh.ruff";
  ty = "astral-sh.ty";
  tokyo = "enkia.tokyo-night";
  layered = profile {
    forkExtensions = {
      cursor = [ clangd tokyo ruff ];
      antigravity = [ "Astral-Sh.Ty" ];
    };
    sharedSettings = {
      "editor.rulers" = [ 80 120 ];
      "files.watcherExclude"."**/output/**" = true;
      "[python]"."editor.formatOnSave" = true;
    };
    settingsByEditor = {
      vscode."files.associations"."*.demo" = "plaintext";
      cursor = {
        "editor.rulers" = [ 90 ];
        "[python]"."editor.formatOnSave" = false;
      };
      antigravity."editor.fontSize" = 16;
    };
  };
  code = rendered layered "vscode";
  cursor = rendered layered "cursor";
  antigravity = rendered layered "antigravity";
  noProviders = rendered (profile { exclude = [ clangd tokyo ruff ty ]; }) "vscode";
  noExtensions = rendered (profile { groups = []; remotePlatforms.example = "linux"; }) "vscode";
  languageFork = rendered (profile {
    forkExtensions.cursor = [
      clangd ruff "ms-vscode.cmake-tools" "ms-python.vscode-python-envs" "redhat.vscode-yaml"
      "astro-build.astro-vscode" "anthropic.claude-code"
    ];
    settingsByEditor.cursor."[dockercompose]"."editor.tabSize" = 4;
  }) "cursor";
  native = import ../development/llvm.nix { inherit pkgs; };
  clangdPath = "${native.clangTools}/bin/clangd";
  zed = rendered editor "zed";
  helix = builtins.fromTOML (builtins.unsafeDiscardStringContext
    editor.files.".config/setup/templates/helix-languages.toml");
  pythonOnly = rendered (profile { forkExtensions.cursor = [ "ms-python.python" ]; }) "cursor";
  history = "donjayamanne.githistory";
  ltex = "ltex-plus.vscode-ltex-plus";
  withoutWritingTools = profile { exclude = [ history ltex ]; };
  writingFork = profile { exclude = [ history ltex ]; forkExtensions.cursor = [ ltex ]; };
  containsServer = e: builtins.any (p: p.outPath == pkgs.ltex-ls-plus.outPath) e.packages;
  rejected = options: !(builtins.tryEval (profile options)).success;
in
assert !(builtins.elem onePassword ids);
assert builtins.length matches == 1 && (builtins.head matches).nixVersion == "1.0.5";
assert builtins.filter (entry: entry.id != onePassword) (selected enabled) == manifest;
assert selected (profile { withOnePassword = true; exclude = [ onePassword ]; }) == manifest;
assert selected (profile { withOnePassword = true; extensionMode = "staged"; }) == selected enabled;
assert !(builtins.tryEval (profile { withOnePassword = true; extensionMode = "catalog"; })).success;
assert enabled.files.".config/setup/templates/vscode-settings.json" == editor.files.".config/setup/templates/vscode-settings.json";
assert builtins.all (id: builtins.elem id ids) [
  "platformio.platformio-ide" "ms-vscode.cpptools" "anthropic.claude-code"
  "ms-toolsai.jupyter-keymap" "ms-toolsai.jupyter-renderers"
  "ms-toolsai.vscode-jupyter-cell-tags" "ms-toolsai.vscode-jupyter-slideshow"
  "ms-vscode-remote.remote-ssh-edit" "ms-vscode.remote-explorer"
  "ms-python.vscode-python-envs" "tintinweb.graphviz-interactive-preview"
];
assert settings."platformio-ide.useBuiltinPIOCore" == false;
assert settings."platformio-ide.customPATH" == "${pkgs.platformio}/bin";
assert settings."C_Cpp.intelliSenseEngine" == "disabled";
assert settings."C_Cpp.formatting" == "disabled" && !settings."C_Cpp.codeAnalysis.clangTidy.enabled";
assert settings."lldb.library" == "${native.llvm.lldb}/lib/liblldb${pkgs.stdenv.hostPlatform.extensions.sharedLibrary}";
assert settings."[mdx]"."editor.defaultFormatter" == "unifiedjs.vscode-mdx";
assert !(settings ? "github.copilot.enable") && !(cursor ? "inlineChat.notebookAgent");
assert let trustedCode = rendered (profile { trusted = true; }) "vscode"; in
  trustedCode."github.copilot.nextEditSuggestions.enabled" && !trustedCode."github.copilot.enable".yaml
  && trustedCode."inlineChat.notebookAgent";
assert builtins.all (s:
  s."terminal.integrated.scrollback" == 50000 && s."editor.accessibilitySupport" == "auto" &&
  s."explorer.confirmDelete" && s."files.enableTrash" && !s."editor.formatOnSave" &&
  !(s ? "settingsSync.ignoredSettings") && !(s ? "settingsSync.ignoredExtensions") &&
  !(s ? "cmake.configureEnvironment")
) [ code cursor antigravity ];
assert zed.lsp.clangd.binary == { path = clangdPath; arguments = settings."clangd.arguments"; };
assert zed.languages.Python.language_servers == [ "ty" "ruff" ];
assert helix.language-server.clangd == { command = clangdPath; args = settings."clangd.arguments"; };
assert builtins.all (name: builtins.any (lang:
  lang.name == name && lang.language-servers == [ "clangd" ] &&
  lang.debugger.command == "${native.llvm.lldb}/bin/lldb-dap" &&
  map (t: t.request) lang.debugger.templates == [ "launch" "attach" ]
) helix.language) [ "c" "cpp" ];
assert settings."python.languageServer" == "None";
assert settings."extensions.autoUpdate" == "off";
assert builtins.all (id: builtins.elem id ids) [ history ltex ];
assert !(builtins.elem "analytic-signal.preview-mp4" ids);
assert settings."workbench.editorAssociations"."*.mp4" == "vscode.videoPreview";
assert settings."gitHistory.sideBySide";
assert settings."extensions.supportUntrustedWorkspaces" == {
  ${history}.supported = false;
  ${ltex}.supported = false;
};
assert settings."ltex.ltex-ls.path" == "${pkgs.ltex-ls-plus}";
assert settings."ltex.languageToolHttpServerUri" == "";
assert containsServer editor && !(containsServer withoutWritingTools);
assert builtins.all (s: !(s ? "ltex.ltex-ls.path") && !(s ? "gitHistory.sideBySide")
  && !(s ? "extensions.supportUntrustedWorkspaces"))
  [ (rendered withoutWritingTools "vscode") cursor antigravity ];
assert containsServer writingFork;
assert (rendered writingFork "cursor")."ltex.ltex-ls.path" == "${pkgs.ltex-ls-plus}";
assert !((rendered writingFork "vscode") ? "ltex.ltex-ls.path");
assert !(cursor ? "workbench.editorAssociations");
assert builtins.all (s: s."editor.rulers" == [ 80 120 ] && s."[python]"."editor.formatOnSave")
  [ code antigravity ];
assert builtins.all (s:
  s."files.watcherExclude" == { "**/.lake/**" = true; "**/output/**" = true; } &&
  s."terminal.integrated.fontFamily" == "Ubuntu Mono" &&
  s."security.workspace.trust.enabled" &&
  !(s ? "chat.tools.global.autoApprove")
) [ code cursor antigravity ];
assert code."files.associations"."*.demo" == "plaintext" && code."files.associations"."*.lean" == "lean4";
assert cursor."files.associations"."*.h" == "cpp" && cursor."files.associations"."*.cu" == "cuda-cpp";
assert !(cursor."files.associations" ? "*.lean") && !(antigravity."files.associations" ? "*.h");
assert builtins.all (s:
  s."files.associations"."*.ts" == "typescript" && s."files.associations"."*.tsx" == "typescriptreact" &&
  s."workbench.startupEditor" == "newUntitledFile" && s."window.zoomLevel" == 1 &&
  s."editor.suggestSelection" == "first"
) [ code cursor antigravity noExtensions ];
assert builtins.all (s: s."chat.fontSize" == 14 && s."chat.editor.wordWrap" == "on"
  && s."workbench.editor.empty.hint" == "hidden") [ code antigravity ];
assert !(cursor ? "chat.fontSize") && !(cursor ? "workbench.editor.empty.hint");
assert cursor."cursor.composer.codeBlockWordWrap" && cursor."cursor.composer.conversationDensity" == "compact-ungrouped";
assert cursor."cursor.cpp.disabledLanguages" == [ "yaml" ];
assert settings."mlir.server_path" == "${pkgs.llvmPackages.mlir}/bin/mlir-lsp-server";
assert settings."mlir.pdll_server_path" == "${pkgs.llvmPackages.mlir}/bin/mlir-pdll-lsp-server";
assert settings."mlir.tablegen_server_path" == "${pkgs.llvmPackages.mlir}/bin/tblgen-lsp-server";
assert settings."rust-analyzer.server.path" == "rust-analyzer" && settings."nix.serverPath" == "nixd";
assert settings."ty.completions.autoImport" && !(settings ? "python.analysis.autoImportCompletions");
assert pythonOnly."python.terminal.activateEnvironment" == false
  && !(pythonOnly ? "python-envs.terminal.autoActivationType");
assert builtins.all (s:
  !s."clangd.checkUpdates" && s."[cpp]" == s."[cuda-cpp]" &&
  s."[cpp]"."editor.semanticHighlighting.enabled" && s."[cpp]"."editor.wordBasedSuggestions" == "off" &&
  s."[cpp]"."editor.suggest.insertMode" == "replace" &&
  !s."cmake.configureOnOpen" && !s."cmake.configureOnEdit" && !s."cmake.automaticReconfigure" &&
  s."cmake.skipConfigureIfCachePresent" && s."cmake.configureArgs" == [] &&
  s."cmake.useCMakePresets" == "auto" && s."cmake.preferredGenerators" == [ "Ninja" ] &&
  s."cmake.environment" == { inherit (native.paths) CC CXX; } &&
  s."cmake.configureSettings".CMAKE_EXPORT_COMPILE_COMMANDS &&
  s."python-envs.terminal.autoActivationType" == "off" && s."python-envs.alwaysUseUv" &&
  !(s ? "python.terminal.activateEnvironment") && !(s ? "python.defaultInterpreterPath") &&
  s."astro.content-intellisense" && s."claudeCode.preferredLocation" == "sidebar" &&
  !(s ? "claudeCode.allowDangerouslySkipPermissions") && !(s ? "claudeCode.initialPermissionMode") &&
  s."[dockercompose]"."editor.defaultFormatter" == "redhat.vscode-yaml" &&
  s."[dockercompose]"."editor.quickSuggestions".strings && !(s ? "[github-actions-workflow]")
) [ code languageFork ];
assert code."[dockercompose]"."editor.tabSize" == 2 && languageFork."[dockercompose]"."editor.tabSize" == 4;
assert builtins.all (s: builtins.all (key: !(builtins.hasAttr key s)) [
  "mlir.server_path" "lean4.alwaysAskBeforeInstallingLeanVersions" "rust-analyzer.server.path"
  "platformio-ide.customPATH" "nix.enableLanguageServer" "latex-workshop.latex.autoBuild.run"
  "remote.SSH.remotePlatform" "cmake.configureOnOpen" "astro.content-intellisense" "[dockercompose]"
  "python-envs.terminal.autoActivationType" "claudeCode.preferredLocation"
]) [ noExtensions cursor antigravity ];
assert !(noExtensions ? "[cpp]") && !(noExtensions ? "clangd.path") && !(noExtensions ? "lldb.library");
assert cursor."editor.rulers" == [ 90 ] && !(cursor."[python]"."editor.formatOnSave");
assert cursor."editor.fontSize" == 14 && antigravity."editor.fontSize" == 16;
assert cursor."extensions.autoUpdate" == false && antigravity."extensions.autoUpdate" == false;
assert builtins.all (s:
  s."clangd.path" == clangdPath && s."C_Cpp.intelliSenseEngine" == "disabled" &&
  s."clangd.arguments" == [ "--background-index" "--clang-tidy" ] && !s."clangd.useScriptAsExecutable" &&
  s."[c]"."editor.defaultFormatter" == clangd && s."[objective-cpp]" == s."[cpp]" &&
  s."workbench.colorTheme" == "Tokyo Night" &&
  s."[python]"."editor.defaultFormatter" == ruff &&
  s."[python]"."editor.codeActionsOnSave"."source.organizeImports.ruff" == "explicit"
) [ code cursor ];
assert builtins.all (s: s."ty.importStrategy" == "fromEnvironment" &&
  !s."ty.disableLanguageServices" && s."python.languageServer" == "None") [ code antigravity ];
assert !(cursor ? "python.languageServer") && !(cursor ? "ty.importStrategy");
assert !(antigravity."[python]" ? "editor.defaultFormatter") && !(antigravity ? "workbench.colorTheme");
assert builtins.all (s: !(s ? "workbench.colorTheme") && !(s ? "C_Cpp.intelliSenseEngine")
  && !(s ? "python.languageServer") && !(s ? "ruff.importStrategy"))
  [ noProviders (rendered editor "cursor") (rendered editor "antigravity") ];
assert parse layered.files.".config/setup/templates/cursor-extension-requirements.json" == [ ruff tokyo clangd ];
assert parse layered.files.".config/setup/templates/antigravity-extension-requirements.json" == [ ty ];
assert !(editor.files ? ".config/setup/templates/cursor-extension-requirements.json");
assert selected layered == manifest;
assert builtins.all rejected [
  { sharedSettings = [ ]; }
  { sharedSettings."invalid.type" = x: x; }
  { sharedSettings."update.mode" = "default"; }
  { sharedSettings."extensions.autoCheckUpdates" = true; }
  { sharedSettings."extensions.supportUntrustedWorkspaces".${ltex}.supported = true; }
  { sharedSettings."chat.tools.global.autoApprove" = true; }
  { sharedSettings."[python]"."security.workspace.trust.enabled" = false; }
  { settingsByEditor.cursor."extensions.autoUpdate" = true; }
  { settingsByEditor.antigravity.security.workspace.trust.enabled = false; }
  { settingsByEditor.vscode."window.openFilesInNewWindow" = "off"; }
  { settingsByEditor.vscode."chat.tools.terminal.autoApprove" = {}; }
  { settingsByEditor.misspelled = {}; }
  { forkExtensions.vscode = [ ruff ]; }
  { forkExtensions.cursor = [ ty "Astral-Sh.Ty" ]; }
  { forkExtensions.antigravity = [ "invalid" ]; }
  { extensionMode = "catalog"; workstation = false; forkExtensions.cursor = [ ty ]; }
];
true
