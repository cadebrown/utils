$env.config.history.max_size = 1000000
if "MANPAGER" not-in $env { $env.MANPAGER = ($env.PAGER? | default "less") }
alias g = git
alias gst = git status --branch --show-stash
alias gd = git diff
alias gds = git diff --stat
alias gdc = git diff --cached
alias gl = git log --oneline --decorate --graph
alias gco = git checkout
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
