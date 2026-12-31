# Native files take precedence. Keep suggestions for uncovered commands
# local and bounded to the first word. In particular, never invoke Elan or
# request service-specific help from a provider while completing a line.
{ pkgs, tools }:
let
  inherit (pkgs) lib;
  selected = name: builtins.elem name tools;
  available = lib.filterAttrs (cmd: _:
    selected ({ lake = "elan"; claude = "claude-code"; }.${cmd} or cmd));
  common = available {
    lake = [ "build" "cache" "check-build" "check-lint" "check-test" "clean" "env" "exe" "init"
      "lean" "lint" "new" "pack" "query" "run" "script" "scripts" "serve" "test" "unpack" "update" ];
    wrangler = [ "build" "complete" "d1" "deploy" "deployments" "dev" "docs" "hyperdrive"
      "init" "kv" "pages" "queues" "r2" "secret" "tail" "types" "versions" "whoami" "workflows" ];
    gwscli = [ "auth" "calendar" "chat" "commands" "docs" "drive" "gmail" "help" "logging"
      "people" "privacy" "sheets" "skills" "slides" "tasks" "terms" "version" ];
    ccache = [ "--config-path" "--dir" "--dry-run" "--help" "--show-compression" "--show-config"
      "--show-log-stats" "--show-stats" "--version" ];
    sccache = [ "--dist-status" "--help" "--show-adv-stats" "--show-stats" "--start-server"
      "--stats-format" "--stop-server" "--version" ];
    claude = [ "auth" "doctor" "mcp" "plugin" "--continue" "--help" "--model" "--print"
      "--resume" "--version" ];
  };
  # These commands already ship files for the other three shells.
  nuWords = common // available {
    codex = [ "agents" "app" "exec" "features" "fork" "help" "mcp" "resume" "review" ];
    opencode = [ "acp" "auth" "mcp" "models" "plugin" "run" "session" "stats" ];
    git = [ "add" "branch" "commit" "diff" "fetch" "log" "pull" "push" "rebase" "restore"
      "show" "stash" "status" "switch" "worktree" ];
  };
  each = render: lib.concatStringsSep "\n" (lib.mapAttrsToList
    (cmd: words: render cmd (lib.concatStringsSep " " words)) common);
  # Nu resolves source paths at parse time. Only name providers from the
  # selected package set. Each script is an immutable package output.
  vendor = [ "atuin" "starship" "zoxide" "yazi" "ya" ] ++
    builtins.filter selected [ "just" "ruff" "ty" "uv" "tinymist" "tree-sitter" "zizmor" ];
in {
  zsh = lib.optionalString (common != {}) ''
    _setup_first_word() {
      if (( CURRENT != 2 )); then _default; return; fi
      case $words[1] in
        ${each (cmd: choices: "${cmd}) compadd -- ${choices} ;;")}
      esac
    }
    compdef -n _setup_first_word ${lib.concatStringsSep " " (builtins.attrNames common)}
  '';
  bash = lib.optionalString (common != {}) ''
    _setup_first_word() {
      local choices word
      COMPREPLY=()
      (( COMP_CWORD == 1 )) || return 0
      case $1 in
        ${each (cmd: choices: "${cmd}) choices='${choices}' ;;")}
      esac
      while IFS= read -r word; do COMPREPLY+=("$word"); done < <(compgen -W "$choices" -- "$2")
    }
    ${each (cmd: _: ''
      complete -p ${cmd} >/dev/null 2>&1 || complete -o default -F _setup_first_word ${cmd}
    '')}
  '';
  fish = each (cmd: choices: ''
    complete -c ${cmd} -n '__fish_is_first_token' -xa '${choices}'
  '');
  nu = lib.concatMapStrings (name:
    let package = if name == "ya" then pkgs.yazi else pkgs.${name};
    in "source ${package}/share/nushell/vendor/autoload/${name}.nu\n"
  ) vendor + lib.optionalString (nuWords != {}) ''
    # Rex provides its own completer. Delegate other commands unchanged.
    let original = $env.config.completions.external.completer?
    let first_words = ('${builtins.toJSON nuWords}' | from json)
    $env.config.completions.external.enable = true
    $env.config.completions.external.completer = {|place|
      let words = $place.command
      if (($words | length) == 2) and ($words.0 in $first_words) {
        $first_words | get $words.0 | where {|choice| $choice | str starts-with $words.1 }
      } else if $original != null {
        do $original $place
      } else {
        null
      }
    }
  '';
}
