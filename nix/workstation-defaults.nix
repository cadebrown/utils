# The lightweight settings layer works without pkgs. Opt into the full
# software selection separately from trusted-agent and local history policies.
# A consumer owns the unfree license policy, identities and service approvals.
# Start with utils.lib.workstationDefaults { inherit pkgs; full = true; }.
# Shared defaults expect the selected modules. To trim the workstation,
# replace lists as units and omit settings for any deselected packages.
# Pass trusted here before rendering the profile. The approved preferences,
# agent limits, editor policy and dispatch environment all follow this flag.
{
  theme ? {},
  full ? false,
  pkgs ? null,
  trusted ? false,
  withOnePassword ? false,
  buildCache ? null,
  agentOptions ? {},
}:
let
  style = import ../desktop/theme.nix theme;
  imports = { "js/ts.updateImportsOnFileMove.enabled" = "always"; };
  base = {
    packageSettings = {
      helix.environment.EDITOR = "hx";
      vscode.environment.VISUAL = "code --wait";
      less.environment = { PAGER = "less"; LESS = "-RF"; };
      bat.files.".config/bat/config" = ''
        --paging=auto
        --style=numbers,changes,header-filename
      '';
      fzf.environment.FZF_DEFAULT_OPTS = builtins.concatStringsSep " " [
        "--height=40%" "--layout=reverse" "--border" "--info=inline"
        "--color=fg:${style.foreground},bg:${style.background},hl:${style.accent}"
        "--color=pointer:${style.cyan},marker:${style.green},border:${style.border}"
      ];
      # A project can still choose its generator, compilers and cache launchers.
      cmake.environment.CMAKE_EXPORT_COMPILE_COMMANDS = "ON";
    };
    options.editors = {
      sharedSettings = {
        "terminal.integrated.suggest.enabled" = true;
        "terminal.integrated.shellIntegration.history" = 1024;
      };
      settingsByEditor = {
        vscode = imports;
        cursor = imports;
        # Older forks still declare the two language-specific keys.
        antigravity = {
          "javascript.updateImportsOnFileMove.enabled" = "always";
          "typescript.updateImportsOnFileMove.enabled" = "always";
        };
      };
    };
  };
  inherit (pkgs) lib;
  mac = pkgs.stdenv.hostPlatform.isDarwin;
  interactiveShell = "zsh";
  clients = import ../agents/workstation.nix (agentOptions // { inherit pkgs trusted withOnePassword; });
in
assert builtins.all builtins.isBool [ full trusted withOnePassword ];
assert builtins.isAttrs agentOptions && !(agentOptions ? trusted || agentOptions ? pkgs || agentOptions ? withOnePassword);
assert full || (!trusted && !withOnePassword && agentOptions == {} && buildCache == null);
assert !full || pkgs != null;
if !full then base else lib.recursiveUpdate base {
  inherit trusted;
  inherit (clients) preferences servers;
  manageAppUpdates = true;
  reviewUserDefaults = mac;
  reviewedPreferences = lib.optionalAttrs mac {
    # Keep hardware input scopes separate. Preserve the built-in trackpad's
    # tap setting independently of the external trackpad.
    "com.apple.AppleMultitouchTrackpad".Clicking = 0;
    "com.apple.driver.AppleBluetoothMultitouch.trackpad".Clicking = true;
    "NSGlobalDomain@CurrentHost"."com.apple.mouse.tapBehavior" = 1;
    # These preferences record intent. Check the real lock policy separately.
    "com.apple.screensaver" = { askForPassword = 1; askForPasswordDelay = 0; };
  };
  enable = [ "shell" "git" "editors" "desktop" "monitoring" "remote" "agents"
    "development" "media" "data" "containers" "integrations" "harnesses" ];
  extraPackages = clients.packages ++ (with pkgs; [
    sops age restic rclone hyperfine dust duf bottom procs lsof tree-sitter watchexec shellcheck
  ]);
  packageSettings = (import ../development/llvm.nix { inherit pkgs; }).packageSettings // {
    sccache = lib.recursiveUpdate (if buildCache == null then {} else import ../development/cache.nix buildCache)
      (lib.optionalAttrs mac { environment.RUSTC_WRAPPER = "${pkgs.sccache}/bin/sccache"; });
    uv.files.".config/uv/uv.toml" = ''
      # Prefer a compatible interpreter from the profile on a clean machine.
      python-preference = "system"
    '';
  } // lib.optionalAttrs trusted {
    # The dispatcher still requires an explicit run.
    setup.environment.SETUP_DELEGATE_AUTONOMOUS = "1";
  };
  options = {
    inherit (clients) agents harnesses integrations;
    monitoring.extras = true;
    desktop = lib.optionalAttrs mac (import ../desktop/macos/workstation.nix { inherit trusted; }) // {
      inherit interactiveShell theme;
      workstation = true;
      rexFirst = true;
      clipboard = { maxItems = 1000; hours = 72; };
      linuxOptions = {
        firefoxVendorExtensions = true;
        codeDefaults = true;
      };
    };
    remote = {
      inherit interactiveShell;
      rex.enable = true;
      zellij = true;
      manageTmux = true;
      tmuxEntry = if mac then "home" else "xdg";
      allowApplicationClipboard = trusted;
      ghosttyTerminfo = true;
    };
    editors = {
      inherit theme withOnePassword;
      workstation = true;
      autoApproveTools = trusted;
      extensionMode = if mac then "managed" else "staged";
      untrustedFiles = if trusted then "open" else "newWindow";
      # Requirements for separate extension stores. Installing a Code
      # extension never grants a fork access to Microsoft's Marketplace.
      forkExtensions = let
        common = [ "llvm-vs-code-extensions.vscode-clangd" "astral-sh.ty" "charliermarsh.ruff" ];
      in {
        cursor = common ++ [
          "enkia.tokyo-night" "ms-vscode.cmake-tools" "ms-python.vscode-python-envs"
          "astro-build.astro-vscode" "anthropic.claude-code" "redhat.vscode-yaml"
          "unifiedjs.vscode-mdx"
        ];
        antigravity = common;
      };
    };
    media = { withReaper = true; withTeXLive = true; withSpotify = true; };
    data.withSurrealDB = true;
    containers = { withAppleContainer = mac; withDockerClient = true; withQemu = true; };
    development.enable = [
      "python" "rust" "lean" "web" "native" "go" "zig" "swift" "java" "julia" "r" "lua"
      "webExtras" "rustExtras" "languageTools" "ruby" "systemverilog"
      "math" "proofs" "publishing" "research" "localML" "quality" "releaseTools" "buildTools"
      "hdl" "creative" "compilerExtras" "languageExtras" "serviceTools" "expanded" "portable"
    ];
  };
}
