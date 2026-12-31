# Build the exact generated startup files. No user login, SSH connection or
# authorization of a project is needed for this check.
{ pkgs, rexPackage ? null }:
let
  shell = import ./. {
    inherit pkgs rexPackage;
    # Choose representative completion sets without installing their tools.
    tools = [ "elan" "wrangler" "gwscli" "sccache" "claude-code" "codex" "gh" ];
  };
  remote = import ../remote { inherit pkgs; zellij = true; interactiveShell = "zsh"; };
  file = name: pkgs.writeText (builtins.baseNameOf name) shell.files.${name};
  nuConfig = if pkgs.stdenv.hostPlatform.isDarwin
    then "Library/Application Support/nushell/config.nu" else ".config/nushell/config.nu";
  setup = import ../nix/cli.nix { inherit pkgs; };
in pkgs.runCommand "workstation-shell-check" {
  nativeBuildInputs = (with pkgs; [
    bashInteractive zsh fish nushell fzf starship atuin zoxide direnv git ripgrep
  ]) ++ [ setup ] ++ remote.packages;
} ''
  export HOME="$TMPDIR/home"
  export ZDOTDIR="$HOME"
  export XDG_CONFIG_HOME="$HOME/.config"
  export XDG_DATA_HOME="$HOME/.local/share"
  export XDG_CACHE_HOME="$HOME/.cache"
  export TERM=xterm-256color
  mkdir -p "$HOME/.config/fish" "$HOME/.config/atuin" "$XDG_DATA_HOME" "$XDG_CACHE_HOME"
  cp ${file ".config/atuin/config.toml"} "$HOME/.config/atuin/config.toml"
  cp ${file ".config/starship.toml"} "$HOME/.config/starship.toml"
  cp ${file ".config/fish/config.fish"} "$HOME/.config/fish/config.fish"
  mkdir -p "$HOME/.config/ripgrep"
  cp ${file ".config/ripgrep/hidden"} "$HOME/.config/ripgrep/hidden"
  cp ${file ".bashrc"} "$HOME/.bashrc"
  cp ${file ".inputrc"} "$HOME/.inputrc"
  export INPUTRC="$HOME/.inputrc"
  cp ${file ".zshrc"} "$HOME/.zshrc"
  bash -n "$HOME/.bashrc"
  zsh -n "$HOME/.zshrc"
  fish -n "$HOME/.config/fish/config.fish"
  # Discover native completions from the profile, even without XDG_DATA_DIRS.
  share="$HOME/.nix-profile/share"
  mkdir -p "$share/zsh/site-functions" "$share/bash-completion/completions" "$share/fish/vendor_completions.d"
  echo '#compdef fixture-demo' > "$share/zsh/site-functions/_fixture-demo"
  echo 'complete -W example fixture-demo' > "$share/bash-completion/completions/fixture-demo.bash"
  echo 'complete -c fixture-demo -xa example' > "$share/fish/vendor_completions.d/fixture-demo.fish"
  mkdir -p "$HOME/project/.git" "$HOME/project/.venv"
  cd "$HOME/project"
  for sample in normal .hidden .env .git/sample .venv/sample; do echo amber > "$sample"; done
  ln -s normal duplicate
  # A Tab press must not start a toolchain, online account or agent.
  mkdir -p "$HOME/bin"
  for tool in fixture-demo lake gwscli wrangler sccache claude codex gh; do
    printf '#!%s\ntouch "$HOME/ran-client"\nexit 1\n' "${pkgs.runtimeShell}" > "$HOME/bin/$tool"
    chmod +x "$HOME/bin/$tool"
  done
  # Never reach a real Rex server. Only support the completion request
  # issued on the first Tab, not a script generator during shell startup.
  cat > "$HOME/bin/rex" <<'REX'
  #!${pkgs.runtimeShell}
  if [ "$1" = __complete ]; then printf 'session\tManage sessions\n:0\n'; exit 0; fi
  touch "$HOME/ran-client"
  exit 1
  REX
  chmod +x "$HOME/bin/rex"
  export PATH="$HOME/bin:$PATH"
  {
    zsh -dfc 'source "$HOME/.zshrc"'
    ${pkgs.bashInteractive}/bin/bash --noprofile --norc -c 'source "$HOME/.bashrc"'
    fish --no-config -c 'source "$HOME/.config/fish/config.fish"'
    nu --config ${file nuConfig} -c 'let unused = 1'
  } > quiet 2>&1
  test ! -s quiet || { cat quiet; exit 1; }
  # Ignore host startup files that replace the build PATH on nix-darwin.
  # Load the generated user files explicitly for Bash and Fish.
  # Require the hooked widgets and native completions, even if a later
  # successful statement would mask a failed source.
  zsh -dic 'whence -w y && (( $+functions[_setup] && $+functions[_zsh_highlight] && $+functions[_zsh_autosuggest_start] && $+functions[enable-fzf-tab] ))'
  ${pkgs.bashInteractive}/bin/bash --noprofile --norc -ic '
    source "$HOME/.bashrc" && [[ "$(type -P setup)" -ef "${setup}/bin/setup" ]] &&
      type y && complete -p setup && type _comp_initialize &&
      bind -v | grep -qx "set enable-bracketed-paste on" &&
      bind -q menu-complete && bind -q history-search-backward
  '
  fish --no-config -ic 'source "$HOME/.config/fish/config.fish"; and functions -q y; and abbr -q gst; and complete -C "setup " | string match -q "agents*"'
  nu --config ${file nuConfig} -i -c 'if ((which y | is-empty) or (which z | is-empty) or ("setup agents list" not-in (scope commands | get name))) { error make {msg: "Missing Nushell integration"} }'
  zsh -dic '
    [[ $_comps[fixture-demo] == _fixture-demo && $_comps[lake] == _setup_offline_choices ]] || exit 1
    [[ $(whence -p wrangler) == "$HOME/bin/wrangler" ]] || exit 1
    compadd() { shift; print -rl -- "$@"; }
    words=(wrangler d1 migrations ap ignored); CURRENT=4
    [[ $(_setup_offline_choices) == apply ]] || exit 1
    words=(gh pr checks --req); CURRENT=4
    [[ $(_setup_offline_choices) == --required ]] || exit 1
    rgh -l amber .
  ' > zsh-result
  ${pkgs.bashInteractive}/bin/bash --noprofile --norc -ic '
    source "$HOME/.bashrc" && _comp_load fixture-demo && complete -p fixture-demo >/dev/null || exit 1
    [[ $(type -P lake) == "$HOME/bin/lake" ]] || exit 1
    _comp_load lake && complete -p lake | grep -q _setup_offline_choices || exit 1
    COMP_WORDS=(lake bu); COMP_CWORD=1
    _setup_offline_choices
    [[ "$COMPREPLY" == build ]] || exit 1
    COMP_WORDS=(wrangler --env staging d1 execute --loc ignored); COMP_CWORD=5
    _setup_offline_choices
    [[ "$COMPREPLY" == --local ]] || exit 1
    rgh -l amber .
  ' > bash-result
  fish --no-config -ic '
    source "$HOME/.config/fish/config.fish"
    test (command -s gwscli) = "$HOME/bin/gwscli"; or exit 1
    complete -C "fixture-demo ex" | string match -q example; or exit 1
    complete -C "gwscli dr" | string match -q drive; or exit 1
    complete -C "sccache --show-a" | string match -q -- --show-adv-stats; or exit 1
    complete -C "gwscli drive search_files --show-s" | string match -q -- --show-scopes; or exit 1
    complete -C "wrangler r2 bucket cr" | string match -q create; or exit 1
    rgh -l amber .
  ' > fish-result
  nu --config ${file nuConfig} -i -c '
    let values = (do $env.config.completions.external.completer {command: ["wrangler" "dep"]})
    if "deploy" not-in $values { error make {msg: "Missing external completion"} }
    let nested = (do $env.config.completions.external.completer {command: ["wrangler" "r2" "bucket" ""]})
    if "create" not-in $nested { error make {msg: "Missing nested commands"} }
    let flags = (do $env.config.completions.external.completer {command: ["gh" "pr" "checks" "--req"]})
    if "--required" not-in $flags { error make {msg: "Missing generated flag"} }
    rgh -l amber .
  ' > nu-result
  printf "./.hidden\n./normal\n" > expected
  for result in zsh-result bash-result fish-result nu-result; do
    sort "$result" | diff -u expected -
  done
  test ! -e "$HOME/ran-client"
  ${pkgs.lib.optionalString (rexPackage != null) ''
    export REX_AUTOSTART=0
    ${rexPackage}/bin/rex version
    zsh -dic 'whence -w _rex'
    ${pkgs.bashInteractive}/bin/bash --noprofile --norc -ic 'source "$HOME/.bashrc" && complete -p rex'
    fish --no-config -ic 'source "$HOME/.config/fish/config.fish"; and complete -C "rex sess" | string match -q "session*"; and functions -q __rex_perform_completion'
    nu --config ${file nuConfig} -i -c '
      let matches = (do $env.config.completions.external.completer {command: ["rex" "sess"]})
      if $matches.0.value != "session" { error make {msg: "Rex completer lost"} }
    '
    test ! -e "$HOME/ran-client"
  ''}
  ssh-resume --help
  touch "$out"
''
