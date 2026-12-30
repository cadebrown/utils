if status is-interactive; and test "$SETUP_SHELL_DISABLE" != 1
set -g fish_greeting
abbr -a g git
abbr -a gst 'git status --branch --show-stash'
abbr -a gd 'git diff'
abbr -a gds 'git diff --stat'
abbr -a gdc 'git diff --cached'
abbr -a gl 'git log --oneline --decorate --graph'
abbr -a gco 'git checkout'
alias ll 'eza -la --group-directories-first'
alias la 'eza -a'
function y
    set -l tmp (mktemp -t yazi-cwd.XXXXXXXXXX); or return
    command yazi $argv --cwd-file="$tmp"
    set -l result $status
    if test -s "$tmp"
        set -l cwd (cat "$tmp")
        test "$cwd" = "$PWD"; or cd -- "$cwd"
    end
    rm -f -- "$tmp"
    return $result
end
bind up history-prefix-search-backward
bind down history-prefix-search-forward
if test "$TERM" != dumb; and command -q starship; starship init fish | source; end
if command -q zoxide; zoxide init fish | source; end
if command -q fzf; fzf --fish | source; end
if command -q atuin; atuin init fish --disable-up-arrow | source; end
if command -q direnv; direnv hook fish | source; end
if command -q setup; setup completions fish | source; end
end
