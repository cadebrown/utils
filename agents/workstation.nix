# Optional full workstation. Preferences are review inputs. Selecting clients
# here never signs in, starts an MCP server or installs a marketplace plugin.
{
  pkgs,
  trusted ? false,
  withOnePassword ? false,
  withPlugins ? false,
  expandedPlugins ? false,
  claudeExtraPlugins ? [],
  claudeWebSearchLimit ? 1024,
  claudeFallbackModels ? [],
  codexDesktop ? {},
  localHistory ? false,
  redactHistory ? true,
  codexModel ? null,
  codexContext ? null,
  codexMaxConcurrentThreadsPerSession ? (if trusted then 1024 else null),
  codexThreadUnloadDelaySecs ? null,
  claudeModel ? null,
  claudeContext ? null,
  piProvider ? null,
  piModel ? null,
  agentEffort ? "high",
  opencodeModel ? null,
  opencodeEffort ? null,
  chromeDevtoolsExecutable ? null,
  peekabooBridgeSocket ? null,
  extraContext ? "",
}:
let
  inherit (pkgs) lib;
  agentChrome = import ./agent-chrome.nix { inherit pkgs; chromeExecutable = chromeDevtoolsExecutable; };
  mac = pkgs.stdenv.hostPlatform.isDarwin;
  effort = agentEffort;
  services = import ../integrations/agent-services.nix {
    inherit pkgs;
    enable = [
      "openaiDeveloperDocs" "claude-docs" "context7" "deepwiki" "grep"
      "nixos" "lean-lsp" "playwright" "asta" "huggingface" "github" "cloudflare"
      "google-drive" "google-docs" "google-sheets" "google-slides" "google-calendar"
      "google-gmail" "google-chat" "google-tasks" "google-people"
      "cloud-run" "cloud-resmgr" "cloud-storage" "bigquery"
    ];
  };
  pluginPolicy = import ../harnesses/plugin-policy.nix {
    inherit lib mac;
    expanded = expandedPlugins;
    claudeExtras = claudeExtraPlugins;
  };
  validName = name: name == null || (builtins.isString name && name != "");
  contextFor = model: size:
    size == null || (model != null && builtins.isInt size && size > 0);
  shellEnv = { MPLBACKEND = "Agg"; GIT_OPTIONAL_LOCKS = "0"; };
in
assert lib.all builtins.isBool [ trusted withOnePassword withPlugins localHistory redactHistory ];
assert redactHistory || localHistory;
assert builtins.isBool expandedPlugins && (!expandedPlugins || withPlugins);
assert builtins.isList claudeExtraPlugins && (expandedPlugins || claudeExtraPlugins == []);
assert builtins.isInt claudeWebSearchLimit && claudeWebSearchLimit > 0;
assert builtins.isList claudeFallbackModels && lib.all (n: n != null && validName n) claudeFallbackModels;
assert builtins.isAttrs codexDesktop && lib.all (key: builtins.elem key [
  "appearanceDarkChromeTheme" "appearanceDarkCodeThemeId" "git-branch-prefix"
  "git-pull-request-merge-method" "reviewDelivery" "worktree-upstream-refresh-mode"
  "ambient-suggestions-enabled" "appshotAlwaysSendToMini" "toys-audio-visualizer-enabled"
]) (builtins.attrNames codexDesktop);
assert lib.all validName [ codexModel claudeModel piProvider piModel opencodeModel ];
assert builtins.elem agentEffort [ "low" "medium" "high" "xhigh" "max" ];
assert codexMaxConcurrentThreadsPerSession == null ||
  (builtins.isInt codexMaxConcurrentThreadsPerSession && codexMaxConcurrentThreadsPerSession > 0);
assert codexThreadUnloadDelaySecs == null ||
  (builtins.isInt codexThreadUnloadDelaySecs && codexThreadUnloadDelaySecs >= 0);
assert opencodeEffort == null || builtins.elem opencodeEffort [ "none" "minimal" "low" "medium" "high" "xhigh" "max" ];
assert contextFor codexModel codexContext && contextFor claudeModel claudeContext;
assert piProvider != null -> (codexModel != null || piModel != null);
assert builtins.isString extraContext;
assert chromeDevtoolsExecutable == null
  || (builtins.isString chromeDevtoolsExecutable && chromeDevtoolsExecutable != "");
assert peekabooBridgeSocket == null
  || (builtins.isString peekabooBridgeSocket && peekabooBridgeSocket != "");
{
  packages = services.packages
    ++ [ agentChrome ]
    ++ lib.optional pkgs.stdenv.hostPlatform.isLinux pkgs.libnotify
    ++ lib.optional mac (import ../development/groups/studio/peekaboo.nix { inherit pkgs; });
  servers = services.servers
    // {
      playwright = {
        command = "agent-chrome";
        args = [ "mcp-playwright" ];
      };
    }
    // lib.optionalAttrs mac {
      # Native macOS computer use (Peekaboo) and DOM-level browser control.
      # Peekaboo's app and CLI are Developer-ID signed, so TCC grants follow the
      # signature across Nix store upgrades. Grant Accessibility and Screen
      # Recording to peekaboo in System Settings before native UI control.
      # Optional bridge socket pin avoids races when several MCP clients spawn
      # at once and otherwise discover different on-demand bridge sockets.
      peekaboo = {
        command = "peekaboo";
        args = [ "mcp" "serve" "--allow-foreground" "--allow-temporary-clipboard" ]
          ++ lib.optionals (peekabooBridgeSocket != null) [ "--bridge-socket" peekabooBridgeSocket ];
      };
    }
    // {
      chrome-devtools = {
        command = "agent-chrome";
        # One persistent profile is shared by every client. Isolated test
        # browsers stay on playwright-cli and project suites.
        args = [ "mcp-devtools" ];
      };
    }
    // lib.optionalAttrs withOnePassword {
    "1password" = {
      command = if mac then "/Applications/1Password.app/Contents/MacOS/1password-mcp"
        else "/run/current-system/sw/bin/1password-mcp";
      args = [];
    };
  };

  preferences = {
    codex = {
      model_reasoning_effort = effort;
      plan_mode_reasoning_effort = effort;
      project_doc_max_bytes = 1048576;
      tool_output_token_limit = 50000;
      web_search = "live";
      project_doc_fallback_filenames = [ "AGENTS.md" "CLAUDE.md" ];
      model_verbosity = "low";
      check_for_update_on_startup = false;
      service_tier = "default";
      features = {
        multi_agent_v2 = true;
        prevent_idle_sleep = true;
        fast_mode = false;
        ultrafast_mode = false;
      } // lib.optionalAttrs localHistory { memories = true; };
      shell_environment_policy.set = shellEnv;
      desktop = {
        appearanceTheme = "dark";
        autoInstallUpdatesWhenIdle = false;
        preventSleepWhileRunning = true;
        keepRemoteControlAwakeWhilePluggedIn = true;
        conversationDetailMode = "STEPS_COMMANDS";
        composerPlainTextMode = true;
        show-context-window-usage = true;
        followUpQueueMode = "steer";
        sansFontSize = 16;
        pagesFontSize = 16;
        codeFontSize = 14;
        usePointerCursors = true;
        browser-show-full-url = true;
        git-always-force-push = false;
        worktree-auto-cleanup-enabled = false;
        sidebar-show-projects-in-recents = false;
      } // codexDesktop // lib.optionalAttrs localHistory { autoArchiveAfterDays = 0; };
      agents = {
        enabled = true;
        default_subagent_reasoning_effort = effort;
      } // lib.optionalAttrs trusted { max_depth = 16; }
        // lib.optionalAttrs (codexMaxConcurrentThreadsPerSession != null) {
          max_concurrent_threads_per_session = codexMaxConcurrentThreadsPerSession;
        };
    } // lib.optionalAttrs (codexModel != null) { model = codexModel; }
      // lib.optionalAttrs (codexContext != null) { model_context_window = codexContext; }
      // lib.optionalAttrs (codexThreadUnloadDelaySecs != null) {
        thread_unload_delay_secs = codexThreadUnloadDelaySecs;
      }
      // lib.optionalAttrs withPlugins { plugins = pluginPolicy.codexSettings; }
      // lib.optionalAttrs localHistory {
        history.persistence = "save-all";
        memories = { generate_memories = true; use_memories = true; };
      } // lib.optionalAttrs trusted {
        default_permissions = ":danger-full-access";
        approval_policy = "never";
      };

    claude = {
      statusLine = { type = "command"; command = "setup agents statusline"; };
      effortLevel = effort;
      idleCompaction = false;
      fastMode = false;
      spinnerTipsEnabled = false;
      theme = "dark";
      skillListingBudgetFraction = 0.1;
      promptCacheTtl = "1h";
      env = shellEnv // {
        CLAUDE_CODE_SHELL = "${pkgs.zsh}/bin/zsh";
        DISABLE_AUTOUPDATER = "1";
        CLAUDE_CODE_DISABLE_FAST_MODE = "1";
        BASH_DEFAULT_TIMEOUT_MS = "300000";
        BASH_MAX_TIMEOUT_MS = "900000";
        BASH_MAX_OUTPUT_LENGTH = "100000";
        MAX_MCP_OUTPUT_TOKENS = "50000";
        CLAUDE_CODE_FILE_READ_MAX_OUTPUT_TOKENS = "50000";
      } // lib.optionalAttrs trusted {
        CLAUDE_CODE_EXPERIMENTAL_AGENT_TEAMS = "1";
        CLAUDE_CODE_FORK_SUBAGENT = "1";
        CLAUDE_CODE_MAX_CONCURRENT_SUBAGENTS = "1024";
        CLAUDE_CODE_MAX_WEB_SEARCHES_PER_SESSION = toString claudeWebSearchLimit;
        CLAUDE_CODE_MAX_SUBAGENT_SPAWN_DEPTH = "16";
        CLAUDE_CODE_WORKFLOW_MAX_CONCURRENT_AGENTS = "256";
      };
    } // lib.optionalAttrs (claudeModel != null) { model = claudeModel; }
      // lib.optionalAttrs (claudeContext != null) {
        modelSettings.${claudeModel}.autoCompactWindow = claudeContext;
      } // lib.optionalAttrs (claudeFallbackModels != []) { fallbackModel = claudeFallbackModels; }
      // lib.optionalAttrs withPlugins pluginPolicy.claudeSettings
      // lib.optionalAttrs localHistory { cleanupPeriodDays = 3650; }
      // lib.optionalAttrs trusted {
        teammateMode = "auto";
        permissions.defaultMode = "bypassPermissions";
        skipDangerousModePermissionPrompt = true;
        sandbox.enabled = false;
      };

    pi = {
      shellPath = "${pkgs.bashInteractive}/bin/bash";
      theme = "system";
      defaultThinkingLevel = effort;
      defaultProjectTrust = if trusted then "always" else "ask";
      terminal.showTerminalProgress = true;
      quietStartup = true;
      collapseChangelog = true;
      hideThinkingBlock = false;
      compaction = { enabled = true; reserveTokens = 16384; keepRecentTokens = 20000; };
      retry = { enabled = true; maxRetries = 3; baseDelayMs = 2000; };
    } // lib.optionalAttrs (piProvider != null) {
      defaultProvider = piProvider;
      defaultModel = if piModel != null then piModel else codexModel;
    };
  };

  agents = {
    packageNames = [ "codex" "claude-code" "opencode" "pi-coding-agent" ];
    opencodeMajor = lib.toInt (lib.versions.major pkgs.opencode.version);
    events = { notify = true; record = localHistory; };
    nativeDelegation = trusted;
    roleSettings = lib.mapAttrs (_: _: { inherit effort; }) (import ./roles.nix);
    upstreamSkills = builtins.attrNames (import ./upstream/catalog.nix);
    plugins = {
      development-lsp = "Local Claude Code plugin · check for competing language servers before loading";
      opencode-v1-lsp = "Compatibility preview for OpenCode 1 only";
    } // lib.optionalAttrs withPlugins pluginPolicy.catalog;
    extraContext = ''
      Lead with the answer, the relevant trade-off and how to verify it. For a substantial change, give a short walkthrough with a reproducible example and visual evidence when useful.
      Carry authorized implementation work through verification. Split independent tasks among available specialists when permitted. Keep the selected model and high effort unless requested otherwise. Assign distinct ownership and check the combined result. Continue independent work while resolving failures.
      Manage tools and desktop applications through Nix. Prefer pinned vendor releases if needed. Disable supported self-updaters, record exceptions and check installed versions before applying upgrades. Verify critical security fixes promptly.
      For account setup, start with setup login --plan. Sign in with setup login and verify with setup integrations check NAME. Keep credentials and device approvals with the provider.
      ${lib.optionalString withOnePassword "Check the current client's local 1password MCP connection for Developer Environments. Keep item access and approvals in the desktop app. Never copy private keys, item values or credentials into prompts, logs, Git or the Nix store."}
      Use Zsh for interactive logins and pinned Bash for Bash-specific scripts. Fish and Nushell are also available. Invoke Bash explicitly for remote commands that need it. Never assume a TTY or startup aliases.
      Run ordinary builds without administrator access. For an explicitly authorized privileged action, try sudo -n -N where supported to avoid extending its timestamp. A cached timestamp grants no authority. Never collect passwords, relay input or refresh sudo in the background.
      ${if mac then "For local authentication, use a fresh visible Rex window in the task's named session for a private, single-use script. Show the exact operation, let the user authenticate with Touch ID or their local password and run only the approved work in that terminal. Check the result independently." else "Identify the target and exact approved command before authentication. Keep SSH approvals on the target. Authenticate in the same terminal that runs the command."}
      Use grok for the unified terminal agent. The optional grok-build command opens the desktop editor. Before dispatch, preview setup agents delegate in the intended project and confirm the provider is appropriate.${lib.optionalString trusted " This environment requests automatic approvals for Gemini and OpenCode launches."}
      Use native resume${lib.optionalString localHistory ", local Memex search"} and explicit handoffs for unfinished work. Check the actual job before resuming. Keep private text, credentials and account details out of external tools, public changes and handoffs.
      Use RTK explicitly for noisy output. Leave commands unmodified by default. Inspect raw output for exact diffs, diagnostics and final checks.
      Check the selected account, project and billing scope before cloud operations. A disabled connection stays disabled.
      Follow the project's toolchain. Prefer Rust and Ratatui for reusable CLIs, Python with uv for short experiments, TypeScript for web work and CMake with Ninja for native builds.
      Use podman and podman-compose by default and the real docker client for Docker projects.${lib.optionalString mac " Apple's container CLI is available for Mac-specific workflows."} Keep engines on demand. Verify the endpoint before writing. Preserve images, volumes, contexts and VM disks.
      Signed-in browser work follows the agent-chrome skill and uses the chrome-devtools or Playwright MCP tools attached to the shared agent Chrome. Use an isolated browser for project tests. If a signed-in page shows a login wall, run agent-chrome check and stop for a person to renew that session.
      Check generated profile guides, the active toolchain and the resolved executable before installing a duplicate. Prefer cargo nextest run and cargo test --doc where supported.
      If a provider registry is configured, use setup accounts find TERM and setup accounts show ID before choosing a route. Select by task, approved data, availability, cost and permissions. Prefer a supported CLI when it covers the task. Never silently send a failed local calculation to a hosted service.
      For an exported or generated Lean proof, verify the statement and dependencies. Require an independent fresh check, successful compilation and an axiom audit before certification.
      ${extraContext}
    '';
  };
  harnesses = {
    withPreferences = true;
    inherit opencodeModel opencodeEffort;
    copilotEffort = agentEffort;
    pluginManifest = if withPlugins then pluginPolicy.manifest else null;
    packageNames = [
      # This group resolves the pinned CLI overlay, independently of the GUI.
      "antigravity-cli" "grok-build" "github-copilot-cli" "code-cursor"
      "antigravity-ide" "zed-editor" "gemini-cli"
    ];
    vendorClients = [ "kimi" ];
  };
  integrations = {
    withGoogle = true;
    withGoogleCloud = true;
    history = lib.optionalAttrs localHistory {
      sources = [ "codex" "claude" "opencode" "pi" "cursor" "copilot" "grok" "antigravity" "kimi" ];
      redact = redactHistory;
    };
  };
}
