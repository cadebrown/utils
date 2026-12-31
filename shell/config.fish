if status is-interactive; and test "$SETUP_SHELL_DISABLE" != 1
set -g fish_greeting
if not set -q MANPAGER
    set -gx MANPAGER less
    if test -n "$PAGER"; set -gx MANPAGER "$PAGER"; end
end
begin
    set -l state "$HOME/.local/state"
    if test -n "$XDG_STATE_HOME"; set state "$XDG_STATE_HOME"; end
    for root in "$HOME/.nix-profile" "$state/nix/profiles/profile" "/etc/profiles/per-user/$USER" /run/current-system/sw
        for dir in "$root"/share/fish/{vendor_completions.d,completions}
            test -d "$dir"; or continue
            set dir (path resolve "$dir")
            contains -- "$dir" $fish_complete_path; or set -ga fish_complete_path "$dir"
        end
    end
end
abbr -a g git
abbr -a gst 'git status --branch --show-stash'
abbr -a gd 'git diff'
abbr -a gds 'git diff --stat'
abbr -a gdc 'git diff --cached'
abbr -a gl 'git log --oneline --decorate --graph'
abbr -a gco 'git checkout'
alias ll 'eza -la --group-directories-first'
alias la 'eza -a'
function rgh --wraps rg
    set -lx RIPGREP_CONFIG_PATH "$HOME/.config/ripgrep/hidden"
    command rg $argv
end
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
if command -q git; and command -q fzf; and not bind alt-g >/dev/null 2>&1
    function __setup_pick_commit
        command git rev-parse --git-dir >/dev/null 2>&1; or return
        set -l hash (command git --no-pager log --no-color --no-show-signature -n 500 --format='%h %s' 2>/dev/null \
            | fzf --no-multi --prompt='Git commit> ' | string split -m1 -f1 ' ')
        if string match -qr '^[0-9a-f]{4,64}$' -- "$hash"; commandline --insert -- "$hash"; end
        commandline --function repaint
    end
    bind alt-g __setup_pick_commit
end
end
