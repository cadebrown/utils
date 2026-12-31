# Interactive Bash and Zsh. Never interpret directory arguments as shell code.
alias gb='git branch -vv --sort=-committerdate'
alias gahead='git log --oneline --decorate @{upstream}..HEAD'
alias gbehind='git log --oneline --decorate HEAD..@{upstream}'
datestamp() { command date +%Y%m%d; }
timestamp() { command date +%Y%m%d%H%M%S; }
mkcd() {
  if [[ $# != 1 || -z $1 ]]; then printf '%s\n' 'usage: mkcd DIRECTORY' >&2; return 2; fi
  local dir=$1
  [[ $dir == /* ]] || dir=./$dir
  command mkdir -p -- "$dir" || return
  builtin cd -- "$dir" || return
}
up() {
  local levels=${1-1} parent=''
  case "$#:$levels" in
    0:1|1:[1-9]|1:[1-9][0-9]) ;;
    *) printf '%s\n' 'usage: up [1..99]' >&2; return 2 ;;
  esac
  while (( levels > 0 )); do parent=../$parent; (( levels -= 1 )) || :; done
  builtin cd -- "$parent" || return
}
groot() {
  local root
  root=$(command git rev-parse --show-toplevel) || return
  builtin cd -- "$root" || return
}
