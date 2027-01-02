# Native capability files and writable proposals have different owners.
# package-settings.nix drops references absent from the evaluated profile.
let
  files = paths: { files = paths; };
  templates = names: { templates = map (n: ".config/setup/templates/" + n) names; };
  agent = names: { templates = map (n: ".config/setup/desired/" + n) names; };
  native = name: { native = [ name ]; };
  variable = key: { environment = [ key ]; };
  manual = step: { manual = [ step ]; };
  ghostty = files [ ".config/ghostty/config.ghostty" ];
  auth = manual "Approve the selected account on this machine.";
  installer = manual "Check the installed application against the staged installer.";
in {
  setup = files [ ".config/setup/keys.json" ".config/setup/keyboards/q12-max-southpaw.json" ];
  workstation-defaults = templates [ "macos-defaults.json" "display-brightness.jq" ];
  git = files [ ".config/git/config" ".config/git/ignore" ];
  rustup = files [ ".config/setup/toolchains/rust/rust-toolchain.toml" ".config/setup/toolchains/rust-nightly/rust-toolchain.toml" ]
    // manual "Review the toolchain file. Enroll it once with Rustup without replacing project overrides.";
  lean-workstation = manual "Run lean-workstation status. On a fresh account use enroll, or use link to preserve an existing default.";
  lean-pad = manual "Check the scratch project's lean-toolchain and Mathlib pin before initializing a fresh project.";
  gradle = manual "Review user properties for caching, daemon and parallel settings. Keep account values outside managed files.";
  cmake = files [ ".config/setup/toolchains/llvm.cmake" ".config/setup/toolchains/apple.cmake" ];
  clang-wrapper = files [ ".config/setup/toolchains/llvm.cmake" ];
  llvm = files [ ".config/setup/toolchains/llvm.cmake" ];
  mlir = files [ ".config/setup/toolchains/llvm.cmake" ];
  git-lfs = files [ ".config/git/config" ];
  delta = files [ ".config/git/config" ];
  difftastic = files [ ".config/git/config" ];
  workstation-capture = templates [ "hammerspoon-init.lua" "desktop-adoption.txt" ];
  workstation-clipboard = templates [ "hammerspoon-init.lua" ];
  workstation-window-actions = templates [ "raycast-commands.txt" ];
  ripgrep = files [ ".config/ripgrep/hidden" ];
  zsh = files [ ".zshrc" ];
  zsh-autosuggestions = files [ ".zshrc" ];
  zsh-fzf-tab = files [ ".zshrc" ];
  zsh-syntax-highlighting = files [ ".zshrc" ];
  bash-interactive = files [ ".bashrc" ".inputrc" ];
  bash-completion = files [ ".bashrc" ];
  fish = files [ ".config/fish/config.fish" ];
  nushell = files [ ".config/nushell/config.nu" "Library/Application Support/nushell/config.nu" ];
  starship = files [ ".config/starship.toml" ];
  atuin = files [ ".config/atuin/config.toml" ];
  direnv = files [ ".config/direnv/direnvrc" ];
  btop = files [ ".config/btop/btop.conf" ];
  memex = files [ ".memex/config.toml" ];
  qmd = manual "Check the local index owner and collection roots before rebuilding or launching a search service.";
  podman = manual "Check the selected engine and machine. Start only the requested endpoint and preserve existing volumes.";
  docker = manual "Verify the Docker context before using a local or remote engine.";
  container = manual "Check OS support and image architecture before starting the Apple runtime.";
  restic = manual "Confirm the intended repository, credentials and restore target before any backup or restore.";
  rclone = manual "Confirm the configured remote and account before copying. Keep credentials outside managed files.";
  ssh-resume = files [ ".config/ssh-resume/ssh.conf" ".config/ssh-resume/tmux.conf" ".ssh/config" ".ssh/config.d/50-workstation.conf" ]
    // templates [ "ssh_config" ];
  tmux = files [ ".tmux.conf" ".config/tmux/tmux.conf" ".config/ssh-resume/tmux.conf" ];
  zellij = files [ ".config/zellij/config.kdl" ];
  inherit ghostty;
  ghostty-bin = ghostty;
  rex-app = native "com.superlogical.rex" // templates [ "rex-interface.txt" ]
    // manual "Verify the global shortcut and permissions after sign-in.";
  alt-tab-macos = native "com.lwouis.alt-tab-macos" // manual "Approve window control and previews locally.";
  hammerspoon = native "org.hammerspoon.Hammerspoon" // templates [ "automation.lua" "hammerspoon-init.lua" ];
  linearmouse = native "com.lujjjh.LinearMouse" // templates [ "linearmouse.json" ];
  stats = native "eu.exelban.Stats" // manual "Verify Location Services and Bluetooth for this copy in System Settings.";
  peekaboo = native "boo.peekaboo.mac";
  obs-studio = native "com.obsproject.obs-studio" // templates [ "obs-updates.ini" ];
  thaw = native "com.stonerl.Thaw";
  qlmarkdown = native "org.sbarex.QLMarkdown";
  syntax-highlight = native "org.sbarex.SourceCodeSyntaxHighlight";
  raycast = templates [ "raycast-commands.txt" ] // manual "Verify script paths, indexing, and application permissions.";
  workstation-finder-favorites = templates [ "finder-favorites.txt" ];
  omniwm = templates [ "omniwm-settings.luau" "omniwm-init.luau" "omniwm-shell.luau" ]
    // manual "Verify window control and the physical display arrangement.";
  niri = files [ ".config/niri/config.kdl" ];
  foot = files [ ".config/foot/foot.ini" ];
  tailscale-installer = native "io.tailscale.ipn.macsys" // { manual = installer.manual ++ auth.manual; };
  nvidia-nsight-systems-image = installer;
  vlc-image = installer;
  "1password-installer" = { manual = installer.manual ++ auth.manual; };
  "1password" = auth;
  "1password-cli" = auth;
  gh = auth;
  agent-desktop = manual "Start a named virtual display on demand. Verify the user manager and stop the session after use.";
  agent-desktop-view = manual "Connect to one trusted host through SSH. Viewing is passive unless control is requested.";
  glab = auth;
  google-cloud-sdk = auth;
  gwscli = auth;
  cf = manual "Confirm the intended account and resource before a hosted operation.";
  huggingface-hub = manual "Confirm model access and license terms before downloading weights.";
  # First-use checks are guidance only. Keep local actions independent of optional online enrollment.
  awscli2 = manual "Choose the intended profile and region. Verify the account and role before a cloud operation.";
  cloudflared = manual "Validate local ingress first. Confirm the account and tunnel identity before routing traffic.";
  jfrog-cli = manual "Choose the approved repository endpoint and sign in there before reading or publishing artifacts.";
  modal = manual "Verify the workspace, environment and billing scope before running a remote job.";
  mas = manual "Verify the App Store account and existing entitlement before requesting an app.";
  docker-credential-helpers = manual "Select the credential store for the intended registry. Approve any keychain access locally.";
  kubectl = manual "Check the active context, cluster and namespace before contacting the cluster.";
  kubernetes-helm = manual "Review the chart and values locally. Confirm the target cluster, namespace and release before deploying.";
  stern = manual "Check cluster and namespace access before reading logs. Keep log output private.";
  ntfy-sh = manual "Choose the authorized server, account and topic before publishing a notification.";
  paper-qa = manual "Check the model provider and document permissions before sending any content to a hosted service.";
  excalidraw-cli = manual "Render locally when possible. Verify the workspace account before accessing hosted diagrams.";
  entire = manual "Review the repository's session capture and sharing policy before enabling hooks.";
  wolfram-local-mcp = manual "Confirm the local runtime and its license before use. Never forward a failed computation automatically.";
  reaper = manual "Review the local license and audio device before using the workstation for a recording.";
  zotero = manual "Verify the local library first. Check the account and sync destination before enabling sync.";
  mosh = manual "Verify the SSH identity and remote Mosh support before relying on roaming sessions.";
  eternal-terminal = manual "Confirm the selected remote host already provides the terminal service before connecting.";
  spotify = auth;
  helix = templates [ "helix.toml" "helix-languages.toml" ];
  neovim = manual "The package includes its own settings. Keep existing user plugins separate and review the active editor and language clients.";
  vscode = {
    manual = [ "In Settings Sync: Configure, turn off Settings and Extensions when this profile owns both. Leave other categories as chosen on this device." ];
    templates = (templates [ "vscode-settings.json" "vscode-extensions.json" "vscode/.github/copilot-instructions.md" ]).templates
      ++ (agent [ "vscode-mcp.json" ]).templates;
  };
  cursor = files [ ".cursor/rules/working-agreement.mdc" ] // {
    templates = (templates [ "cursor-settings.json" "cursor-extension-requirements.json" "cursor/AGENTS.md" ]).templates
      ++ (agent [ "cursor-mcp.json" ]).templates;
  };
  antigravity-ide = {
    templates = (templates [ "antigravity-settings.json" "antigravity-extension-requirements.json" ]).templates
      ++ (agent [ "antigravity-mcp.json" ]).templates;
  };
  zed-editor = files [ ".config/zed/AGENTS.md" ] // {
    templates = (templates [ "zed-settings.json" ]).templates ++ (agent [ "zed-mcp.json" ]).templates;
  };
  codex = files [ ".codex/AGENTS.md" ".config/agents/plugin-policy.json" ] // agent [ "codex.toml" "codex-hooks.json" ] // auth;
  claude-code = files [ ".claude/CLAUDE.md" ".config/agents/plugin-policy.json" ".config/agents/lsp/claude/.lsp.json" ]
    // agent [ "claude.json" "claude-mcp.json" "claude-hooks.json" ]
    // variable "DISABLE_AUTOUPDATER" // auth;
  claude-desktop = templates [ "claude-desktop-settings.json" ] // auth;
  antigravity-cli = files [ ".gemini/GEMINI.md" ] // agent [ "antigravity-cli-settings.json" "antigravity-mcp.json" ]
    // variable "AGY_CLI_DISABLE_AUTO_UPDATE";
  gemini-cli = files [ ".gemini/GEMINI.md" ] // agent [ "gemini-settings.json" "gemini-mcp.json" ]
    // variable "GEMINI_CLI_DISABLE_AUTO_UPDATE";
  devin-cli = files [ ".config/devin/AGENTS.md" ] // agent [ "devin-settings.json" "devin-mcp.json" ];
  grok-build = files [ ".grok/AGENTS.md" ] // agent [ "grok-settings.toml" "grok-mcp.toml" ];
  kimi-code = files [ ".kimi-code/AGENTS.md" ] // agent [ "kimi-settings.toml" "kimi-tui-settings.toml" "kimi-mcp.json" ];
  pi-coding-agent = files [ ".pi/agent/AGENTS.md" ] // agent [ "pi.json" "pi-mcp.json" ] // variable "PI_OFFLINE";
  github-copilot-cli = files [ ".copilot/copilot-instructions.md" ] // agent [ "copilot-settings.json" "copilot-mcp.json" ]
    // variable "COPILOT_AUTO_UPDATE";
  opencode = files [ ".config/opencode/AGENTS.md" ] // agent [ "opencode-settings.json" "opencode-major.json" "opencode-mcp.json" ]
    // variable "OPENCODE_DISABLE_AUTOUPDATE";
  harness-inspect = files [ ".config/agents/harnesses.json" ];
}
