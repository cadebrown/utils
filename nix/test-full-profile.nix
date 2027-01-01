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
  expectedGrok = (import ../harnesses/packages/editor-clis.nix { inherit pkgs; }).grok-build;
  grok = builtins.filter (package: pkgs.lib.getName package == "grok-build") p.packages;
  spark = { SUEnableAutomaticChecks = false; SUAutomaticallyUpdate = false; };
  mac = pkgs.stdenv.hostPlatform.isDarwin;
  prefs = if mac then builtins.fromJSON (builtins.unsafeDiscardStringContext
    p.files.".config/setup/templates/macos-defaults.json") else {};
  dev = import ../development/checks.nix { inherit pkgs; };
in
# The full package graph must contain exactly one provider at the reviewed
# revision. A standalone harness test missed an older provider in agents.
assert builtins.map (pkg: pkg.outPath) grok == [ expectedGrok.outPath ];
assert p.inventory.versions.grok-build == expectedGrok.version;
assert !(p.inventory.versions ? cursor-cli);
assert pkgs.lib.versionAtLeast p.inventory.versions.grok-build "2.0.31";
assert bindings.grok-build.groups == [ "harnesses" ];
assert !mac || (prefs.NSGlobalDomain._HIHideMenuBar == false && prefs.NSGlobalDomain.AppleMenuBarVisibleInFullscreen);
assert (bindings ? thaw) == mac;
assert !mac || prefs."com.stonerl.Thaw" == spark;
assert system != "aarch64-darwin" || p.inventory.versions.thaw ==
  (builtins.fromJSON (builtins.readFile ../desktop/macos/permissions/manifest.json)).apps.thaw.referenceVersion;
assert !mac || prefs."boo.peekaboo.mac" == spark // { autoUpdateEnabled = false; };
assert !mac || prefs."com.obsproject.obs-studio" == spark;
assert (!mac && !(bindings ? peekaboo)) || (mac && bindings.peekaboo.native == [ "boo.peekaboo.mac" ]);
assert bindings.obs-studio.native == pkgs.lib.optional mac "com.obsproject.obs-studio";
assert bindings.obs-studio.templates == pkgs.lib.optional mac ".config/setup/templates/obs-updates.ini";
assert !mac || p.files.".config/setup/templates/obs-updates.ini" == "[General]\nEnableAutoUpdates=false\n";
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
{ inherit system; packages = builtins.length p.inventory.tools; grokCli = p.inventory.versions.grok-build; }
