# Evaluate with a pinned nixpkgs instance for each supported workstation system.
{ pkgs }:
let
  editor = import ./. { inherit pkgs; workstation = true; extensionMode = "managed"; };
  parse = text: builtins.fromJSON (builtins.unsafeDiscardStringContext text);
  manifest = parse editor.files.".config/setup/templates/vscode-extensions.json";
  settings = parse editor.files.".config/setup/templates/vscode-settings.json";
  ids = map (entry: entry.id) manifest;
in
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
