{ pkgs, captureCommand ? null, clipboardCommand ? null, omniwmctl ? "omniwmctl", ... }:
let
  root = ".config/setup/templates";
  names = [ "rex" "chrome" "vscode" "zed" "finder" "terminal" ];
  commands = pkgs.runCommand "workstation-window-actions" {} ''
    mkdir -p "$out/bin"
    for script in ${./scripts}/workstation-new-*; do
      install -m755 "$script" "$out/bin/"
    done
  '';
  option = key: value: if value == null then "" else "${key} = ${builtins.toJSON value},";
in {
  packages = [ (import ./hammerspoon.nix { inherit pkgs; }) commands ];
  files = {
    "${root}/automation.lua" = builtins.readFile ./automation.lua;
    "${root}/hammerspoon-init.lua" = ''
      local automation = dofile(os.getenv("HOME") .. "/.config/setup/templates/automation.lua")
      automation.start({
        omniwmctl = ${builtins.toJSON omniwmctl},
        scriptDir = "${commands}/bin",
        ${option "captureCommand" captureCommand}
        ${option "clipboardCommand" clipboardCommand}
      })
    '';
    "${root}/raycast-commands.txt" = ''
      In Applications → Search Scopes, include ~/Applications/Home Manager Apps.
      Keep the standard application folders. Search for an app from each location.
      Add ${commands}/bin as a Raycast Script Commands directory.
      After an upgrade, replace the previous path if it changed. Expect six commands.
      ${builtins.concatStringsSep "\n" (map (name: "workstation-new-${name}") names)}
    '';
  };
}
