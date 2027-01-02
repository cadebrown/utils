# Synthetic inputs only. Exercise client output from both policies without
# launching anything or requiring a consumer's unfree package license policy.
{ pkgs }:
let
  inherit (pkgs) lib;
  inherit (builtins) attrNames elem fromJSON fromTOML;
  defaults = import ./workstation-defaults.nix;
  preset = choices: defaults ({ inherit pkgs; full = true; } // choices);
  plain = preset {};
  cached = (preset { buildCache = { homeDirectory = "/home/test user"; limitGiB = 120; }; }).packageSettings.sccache;
  cache = fromTOML cached.files.".config/sccache/config";
  trusted = preset {
    trusted = true;
    withOnePassword = true;
    agentOptions = {
      codexModel = "example-model";
      codexContext = 250000;
      claudeModel = "example-chat";
      claudeContext = 125000;
      piProvider = "example-provider";
      withPlugins = true;
      localHistory = true;
    };
  };
  changed = lib.recursiveUpdate plain {
    packageSettings.less.environment.LESS = "-R";
    options.agents.upstreamSkills = [ "uv" ];
    options.editors.settingsByEditor.cursor."editor.fontSize" = 19;
  };
  rejected = args: !(builtins.tryEval (preset args).preferences).success;
  render = choice:
    let
      generate = module: options: (import module ({
        inherit pkgs;
        inherit (choice) trusted preferences servers;
      } // options)).files;
      files = generate ../agents choice.options.agents
        // generate ../harnesses choice.options.harnesses
        // generate ../editors choice.options.editors;
      read = name: builtins.unsafeDiscardStringContext files.".config/setup/desired/${name}";
      clients = fromJSON files.".config/agents/clients.json";
    in {
      inherit files clients;
      codex = fromTOML (read "codex.toml");
      claude = fromJSON (read "claude.json");
      pi = fromJSON (read "pi.json");
      gemini = fromJSON (read "gemini-settings.json");
      devin = fromJSON (read "devin-settings.json");
      vscode = fromJSON (builtins.unsafeDiscardStringContext files.".config/setup/templates/vscode-settings.json");
      guides = map (client: files.${client.guidance}) (builtins.attrValues clients);
    };
  base = render plain;
  power = render trusted;
  workers = (render (preset {
    trusted = true;
    agentOptions = {
      codexMaxConcurrentThreadsPerSession = 48;
      codexThreadUnloadDelaySecs = 90;
    };
  })).codex;
  immediate = (render (preset {
    agentOptions.codexThreadUnloadDelaySecs = 0;
  })).codex;
  upstream = attrNames (import ../agents/upstream/catalog.nix);
in
assert !(defaults {} ? trusted);
assert plain.options.monitoring.extras;
assert !(plain.packageSettings.sccache ? files);
assert cached.environment.SCCACHE_CONF == "/home/test user/.config/sccache/config";
assert cache.cache.disk.dir == "/home/test user/.cache/sccache";
assert cache.cache.disk.size == 120 * 1024 * 1024 * 1024;
assert !cache.cache.disk.preprocessor_cache_mode.file_stat_matches;
assert !(builtins.tryEval (import ../development/cache.nix { homeDirectory = "/home/../tmp"; })).success;
assert !(builtins.tryEval (import ../development/cache.nix { homeDirectory = "/home/sample"; limitGiB = -1; })).success;
assert (fromTOML plain.packageSettings.uv.files.".config/uv/uv.toml").python-preference == "system";
assert if pkgs.stdenv.hostPlatform.isDarwin then
  !plain.options.desktop.nativeRex && trusted.options.desktop.nativeRex
  && !(elem "finder-no-trash-warning" plain.options.desktop.sections)
  && elem "finder-no-trash-warning" trusted.options.desktop.sections
  && plain.options.desktop.macos.mouseWheelPixels == 48
  && builtins.length plain.options.desktop.finderList.columns == 14
  && plain.reviewedPreferences."NSGlobalDomain@CurrentHost"."com.apple.mouse.tapBehavior" == 1
else plain.reviewedPreferences == {} && !(plain.options.desktop ? macos);
assert !(builtins.tryEval (defaults { full = true; })).success;
assert rejected { agentOptions.trusted = true; };
assert rejected { trusted = "yes"; };
assert rejected { agentOptions.codexContext = 999; };
assert rejected { agentOptions.codexMaxConcurrentThreadsPerSession = 0; };
assert rejected { agentOptions.codexMaxConcurrentThreadsPerSession = "8"; };
assert rejected { agentOptions.codexThreadUnloadDelaySecs = -1; };
assert rejected { agentOptions.codexThreadUnloadDelaySecs = 0.5; };
assert rejected { agentOptions.claudeContext = 0; };
assert rejected { agentOptions.piProvider = "example-provider"; };
assert rejected { agentOptions.redactHistory = false; };
assert plain.options.agents.upstreamSkills == upstream;
assert lib.all (n: elem n upstream) [ "uv" "lean4" "qmd" "llvm" "blender-core" ];
assert lib.all (n: elem n plain.options.development.enable) [ "python" "hdl" "expanded" "portable" ];
assert changed.options.agents.upstreamSkills == [ "uv" ];
assert changed.packageSettings.less.environment == { PAGER = "less"; LESS = "-R"; };
assert changed.options.editors.settingsByEditor.cursor."editor.fontSize" == 19;
assert changed.options.editors.settingsByEditor.cursor."js/ts.updateImportsOnFileMove.enabled" == "always";
assert !(changed.options.editors.settingsByEditor.vscode ? "editor.fontSize");
assert !plain.trusted && !plain.options.agents.nativeDelegation;
assert !plain.options.remote.allowApplicationClipboard;
assert !(plain.packageSettings ? setup.environment.SETUP_DELEGATE_AUTONOMOUS);
assert !(plain.servers ? "1password") && !(plain.options.integrations.history ? sources);
assert !(base.codex ? model) && !(base.claude ? model) && !(base.pi ? defaultProvider);
assert !(base.codex ? approval_policy) && !(base.codex ? default_permissions);
assert !(base.codex ? plugins) && !(base.claude ? enabledPlugins);
assert !(plain.options.agents.plugins ? "github@openai-curated");
assert trusted.options.agents.plugins ? "github@openai-curated";
assert !(base.codex ? memories) && !(base.claude ? cleanupPeriodDays);
assert base.codex.agents.max_depth == 2 && !(base.codex.agents ? max_concurrent_threads_per_session);
assert !(base.codex ? thread_unload_delay_secs) && !(power.codex ? thread_unload_delay_secs);
assert workers.agents.max_concurrent_threads_per_session == 48 && workers.agents.max_depth == 16;
assert workers.thread_unload_delay_secs == 90 && !(workers.agents ? thread_unload_delay_secs);
assert immediate == base.codex // { thread_unload_delay_secs = 0; };
assert !(base.claude ? permissions) && !(base.claude ? sandbox);
assert base.pi.defaultProjectTrust == "ask";
assert !(base.vscode ? "chat.tools.global.autoApprove");
assert base.vscode."security.workspace.trust.untrustedFiles" == "newWindow";
assert !(base.gemini.general ? defaultApprovalMode) && !(base.devin ? permission_mode);
assert !(base.files ? ".config/setup/desired/cursor-cli-settings.json");
assert power.codex.model == power.pi.defaultModel && power.pi.defaultModel == "example-model";
assert power.claude.modelSettings."example-chat".autoCompactWindow == 125000;
assert power.codex.model_context_window == 250000 && !(power.codex ? model_auto_compact_token_limit);
assert power.codex.default_permissions == ":danger-full-access" && power.codex.approval_policy == "never";
assert power.codex.agents.max_depth == 16 && power.codex.agents.max_concurrent_threads_per_session == 1024;
assert power.claude.permissions.defaultMode == "bypassPermissions" && !power.claude.sandbox.enabled;
assert power.pi.defaultProjectTrust == "always" && power.vscode."chat.tools.global.autoApprove";
assert trusted.packageSettings.setup.environment.SETUP_DELEGATE_AUTONOMOUS == "1";
assert trusted.options.integrations.history.redact;
assert attrNames power.codex.mcp_servers == attrNames (base.codex.mcp_servers // { "1password" = {}; });
assert lib.all (r:
  r.codex.model_reasoning_effort == "high" && r.codex.plan_mode_reasoning_effort == "high"
  && r.codex.agents.default_subagent_reasoning_effort == "high"
  && r.claude.effortLevel == "high" && r.pi.defaultThinkingLevel == "high"
  && r.codex.service_tier == "default" && !r.codex.features.fast_mode
  && !r.codex.features.ultrafast_mode && !r.claude.fastMode
  && attrNames r.clients == attrNames (fromJSON (builtins.readFile ../harnesses/registry.json))
  && r.clients ? grok-build && r.clients ? cursor && !(r.clients ? cursor-cli)
  && lib.all (lib.hasInfix "quick-terminal") r.guides
) [ base power ];
true
