$env.config.history.max_size = 1000000
if "MANPAGER" not-in $env { $env.MANPAGER = ($env.PAGER? | default "less") }
alias g = git
alias gst = git status --branch --show-stash
alias gd = git diff
alias gds = git diff --stat
alias gdc = git diff --cached
alias gl = git log --oneline --decorate --graph
alias gco = git checkout
alias gb = git branch -vv --sort=-committerdate
alias gahead = git log --oneline --decorate '@{upstream}..HEAD'
alias gbehind = git log --oneline --decorate 'HEAD..@{upstream}'
def datestamp [] { date now | format date '%Y%m%d' }
def timestamp [] { date now | format date '%Y%m%d%H%M%S' }

def --env mkcd [dir: string] {
  if ($dir | is-empty) { error make {msg: "usage: mkcd DIRECTORY"} }
  let target = ($dir | path expand --no-symlink)
  mkdir $target
  cd $target
}

def --env up [levels: int = 1] {
  if $levels < 1 or $levels > 99 { error make {msg: "usage: up [1..99]"} }
  cd ($env.PWD | path dirname --num-levels $levels)
}

def --env groot [] {
  let root = (^git rev-parse --show-toplevel | complete)
  if $root.exit_code != 0 { error make {msg: "No Git worktree here"} }
  cd ($root.stdout | str trim --right --char (char newline))
}
alias ll = eza -la --group-directories-first
alias la = eza -a

def --wrapped rgh [...args: string] {
  with-env { RIPGREP_CONFIG_PATH: ($env.HOME | path join ".config" "ripgrep" "hidden") } {
    ^rg ...$args
  }
}

def --env --wrapped y [...args: string] {
  let tmp = (mktemp -t yazi-cwd.XXXXXXXXXX | str trim)
  ^yazi ...$args $"--cwd-file=($tmp)"
  let result = $env.LAST_EXIT_CODE
  let cwd = (open --raw $tmp | str trim)
  rm -f $tmp
  if ($cwd | is-not-empty) and $cwd != $env.PWD { cd $cwd }
  $env.LAST_EXIT_CODE = $result
}

# Evaluate the approved environment at the first prompt and on later changes.
$env.config.hooks.pre_prompt = ($env.config.hooks.pre_prompt? | default [] | append {||
  if (which direnv | is-not-empty) {
    direnv export json | from json | default {} | load-env
  }
})
