usage() {
  echo 'Usage: lean-workstation [status|link|enroll]'
  echo 'status checks the profile. link registers +workstation. enroll also sets a missing default.'
}

fail() {
  printf '%s\n' "$1" >&2
  exit 1
}

(( $# <= 1 )) || { usage >&2; exit 2; }
action=${1-status}
case "$action" in
  status|link|enroll) ;;
  -h|--help) usage; exit 0 ;;
  *) usage >&2; exit 2 ;;
esac

umask 077
[[ ${HOME-} = /* ]] || fail 'An absolute home directory is required.'
export ELAN_HOME="${ELAN_HOME-$HOME/.elan}"
[[ $ELAN_HOME = /* ]] || fail 'ELAN_HOME must be an absolute path.'
# Use the profile name, not its present store path. Elan preserves the path
# passed to toolchain link, so an upgrade or rollback needs no new enrollment.
target=
state=${XDG_STATE_HOME:-$HOME/.local/state}
for root in "$HOME/.nix-profile" "$state/nix/profiles/profile" \
            "$state/home-manager/gcroots/current-home/home-path" \
            "/etc/profiles/per-user/$(id -un)"; do
  candidate="$root/share/lean-workstation/toolchain"
  if [[ $root = /* && $candidate -ef $compiler ]]; then
    target=$candidate
    break
  fi
done
[[ -n $target ]] || fail 'The selected Nix profile does not contain this Lean package.'
settings="$ELAN_HOME/settings.toml"
slot="$ELAN_HOME/toolchains/workstation"
registered=no
if [[ -e $slot || -L $slot ]]; then
  [[ -L $slot && $(readlink "$slot") == "$target" ]] ||
    fail 'Another installation owns the workstation toolchain. Existing files are unchanged.'
  registered=yes
fi
default=none
if [[ -e $settings || -L $settings ]]; then
  [[ -f $settings && ! -L $settings ]] || fail 'Review the nonregular Elan settings file first.'
  current=$(yq -p toml -o json -r '.default_toolchain // ""' "$settings" 2>/dev/null) ||
    fail 'Elan settings could not be read.'
  case "$current" in
    workstation) default=workstation ;;
    "") ;;
    *) default=other ;;
  esac
fi
report() {
  printf 'Lean %s · registered %s · default %s\n' "$version" "$registered" "$default"
}
if [[ $action == status ]]; then
  report
  [[ $registered == yes && $default == workstation ]]
  exit
fi

# Elan rewrites settings when changing its default, dropping comments and
# unknown keys. Only allow a missing file or the exact pristine settings.
if [[ $action == enroll && $default != workstation ]]; then
  [[ $default == none ]] || fail 'Keeping the existing default. Use lean-workstation link for an additional toolchain.'
  if [[ -e $settings ]] && ! cmp -s "$settings" "${target%/*}/empty.toml"; then
    fail 'Keeping customized Elan settings. Use lean-workstation link and review the default separately.'
  fi
fi
cd /
if [[ $registered == no ]]; then
  elan toolchain link workstation "$target"
  registered=yes
fi
if [[ $action == enroll && $default == none ]]; then
  elan default workstation
  default=workstation
fi
report
