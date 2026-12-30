# Build the exact generated startup files. No user login, SSH connection or
# authorization of a project is needed for this check.
{ pkgs, rexPackage ? null }:
let
  shell = import ./. { inherit pkgs rexPackage; };
  remote = import ../remote { inherit pkgs; zellij = true; interactiveShell = "zsh"; };
  file = name: pkgs.writeText (builtins.baseNameOf name) shell.files.${name};
  nuConfig = if pkgs.stdenv.hostPlatform.isDarwin
    then "Library/Application Support/nushell/config.nu" else ".config/nushell/config.nu";
  setup = import ../nix/cli.nix { inherit pkgs; };
in pkgs.runCommand "workstation-shell-check" {
  nativeBuildInputs = (with pkgs; [
    bashInteractive zsh fish nushell fzf starship atuin zoxide direnv git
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
  cp ${file ".bashrc"} "$HOME/.bashrc"
  cp ${file ".zshrc"} "$HOME/.zshrc"
  bash -n "$HOME/.bashrc"
  zsh -n "$HOME/.zshrc"
  fish -n "$HOME/.config/fish/config.fish"
  # Ignore host startup files that replace the build PATH on nix-darwin.
  # Load the generated user files explicitly for Bash and Fish.
  # Require the hooked widgets and native completions, even if a later
  # successful statement would mask a failed source.
  zsh -dic 'whence -w y && (( $+functions[_setup] && $+functions[_zsh_highlight] && $+functions[_zsh_autosuggest_start] && $+functions[enable-fzf-tab] ))'
  ${pkgs.bashInteractive}/bin/bash --noprofile --norc -ic '
    source "$HOME/.bashrc" && [[ "$(type -P setup)" -ef "${setup}/bin/setup" ]] &&
      type y && complete -p setup && type _comp_initialize
  '
  fish --no-config -ic 'source "$HOME/.config/fish/config.fish"; and functions -q y; and abbr -q gst; and complete -C "setup " | string match -q "agents*"'
  nu --config ${file nuConfig} -i -c 'if ((which y | is-empty) or (which z | is-empty) or ("setup agents list" not-in (scope commands | get name))) { error make {msg: "Missing Nushell integration"} }'
  ${pkgs.lib.optionalString (rexPackage != null) ''
    export REX_AUTOSTART=0
    ${rexPackage}/bin/rex version
    zsh -dic 'whence -w _rex'
    ${pkgs.bashInteractive}/bin/bash --noprofile --norc -ic 'source "$HOME/.bashrc" && complete -p rex'
    fish --no-config -ic 'source "$HOME/.config/fish/config.fish"; and functions -q __rex_perform_completion'
  ''}
  ssh-resume --help
  touch "$out"
''
