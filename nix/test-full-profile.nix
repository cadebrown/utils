# Evaluate the documented public preset without a host checkout or account.
{ system ? builtins.currentSystem }:
let
  pkgs = import (import ./test-nixpkgs.nix) {
    inherit system;
    overlays = [ (import ../development/darwin-overlay.nix) ];
    # Evaluate metadata only. A consumer chooses its own software licenses.
    config.allowUnfree = true;
  };
  base = import ./workstation-defaults.nix {
    inherit pkgs;
    full = true;
    buildCache = { homeDirectory = "/home/example"; limitGiB = 20; };
  };
  selection = pkgs.lib.recursiveUpdate base {
    packageSettings.less.environment.LESS = "-R";
    options.editors.settingsByEditor.vscode."editor.fontSize" = 16;
    options.development.cacheNativeBuilds = false;
  };
  p = import ./profile.nix (selection // { inherit pkgs; host = "example"; });
  bindings = p.packageSettingsManifest.packages;
  vscode = builtins.fromJSON (builtins.unsafeDiscardStringContext
    p.files.".config/setup/templates/vscode-settings.json");
  dev = import ../development/checks.nix { inherit pkgs; };
in
assert builtins.deepSeq dev.manifest true;
assert builtins.deepSeq p.files true;
assert builtins.attrNames bindings == p.inventory.tools;
assert p.sessionVariables.LESS == "-R" && p.sessionVariables.PAGER == "less";
assert p.sessionVariables.SCCACHE_CONF == "/home/example/.config/sccache/config";
assert ! (pkgs.lib.hasInfix "/bin/ccache" p.files.".config/setup/toolchains/llvm.cmake");
assert builtins.elem ".inputrc" bindings.bash-interactive.files;
assert builtins.elem ".config/uv/uv.toml" bindings.uv.files;
assert bindings.docker-compose.files == [] && bindings.podman-compose.files == [];
assert vscode."editor.fontSize" == 16;
assert p.inventory.versions ? julia-language-server;
assert p.inventory.versions ? lean-workstation;
assert p.inventory.versions ? native-libs;
assert (bindings ? macprof) == pkgs.stdenv.hostPlatform.isDarwin;
assert !(p.sessionVariables ? SETUP_DELEGATE_AUTONOMOUS);
{ inherit system; packages = builtins.length p.inventory.tools; }
