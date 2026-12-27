{ pkgs, ... }:
{
  packages = with pkgs; [
    fish bashInteractive bash-completion zsh starship fzf zoxide eza bat ripgrep fd jq yq-go
    tree direnv yazi file less unzip zip ubuntu-classic
  ];
  files = {
    ".config/starship.toml" = ''
      add_newline = true
      scan_timeout = 1000
      command_timeout = 3000
      follow_symlinks = false

      [directory]
      truncation_length = 4
      truncate_to_repo = true

      [cmd_duration]
      min_time = 2000

      [hostname]
      ssh_only = true
    '';
    ".config/fish/config.fish" = ''
      if status is-interactive
          set -g fish_greeting
          abbr -a g git
          abbr -a gs 'git status'
          abbr -a gd 'git diff'
          abbr -a gl 'git lg'
          abbr -a gco 'git checkout'
          abbr -a gp 'git push'
          alias ll 'eza -la --group-directories-first'
          if command -q starship
              starship init fish | source
          end
          if command -q zoxide
              zoxide init fish | source
          end
          if command -q fzf
              fzf --fish | source
          end
          if command -q setup
              setup completions fish | source
          end
      end
    '';
    ".bashrc" = ''
      case $- in *i*) ;; *) return ;; esac
      HISTSIZE=100000
      HISTFILESIZE=100000
      HISTCONTROL=ignoredups:erasedups
      shopt -s histappend
      alias g='git'
      alias gs='git status'
      alias gd='git diff'
      alias gl='git lg'
      alias ll='eza -la --group-directories-first'
      source ${pkgs.bash-completion}/share/bash-completion/bash_completion
      if command -v starship >/dev/null 2>&1; then eval "$(starship init bash)"; fi
      if command -v zoxide >/dev/null 2>&1; then eval "$(zoxide init bash)"; fi
      if command -v fzf >/dev/null 2>&1; then eval "$(fzf --bash)"; fi
      if command -v setup >/dev/null 2>&1; then eval "$(setup completions bash)"; fi
    '';
    ".zshrc" = ''
      [[ -o interactive ]] || return
      HISTSIZE=100000
      SAVEHIST=100000
      HISTFILE="''${ZDOTDIR:-$HOME}/.zsh_history"
      setopt HIST_IGNORE_ALL_DUPS SHARE_HISTORY NO_NOMATCH
      autoload -Uz compinit
      compinit -D
      alias g='git'
      alias gs='git status'
      alias gd='git diff'
      alias gl='git lg'
      alias ll='eza -la --group-directories-first'
      if (( $+commands[starship] )); then eval "$(starship init zsh)"; fi
      if (( $+commands[zoxide] )); then eval "$(zoxide init zsh)"; fi
      if [[ -o zle && -t 0 && -t 1 ]] && (( $+commands[fzf] )); then
        eval "$(fzf --zsh)"
      fi
      if (( $+commands[setup] )); then eval "$(setup completions zsh)"; fi
    '';
  };
}
