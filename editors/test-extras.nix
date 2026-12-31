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
assert settings."python.languageServer" == "None";
assert settings."extensions.autoUpdate" == "off";
true
