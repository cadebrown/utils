# Called with Bash strict mode and pinned paths from default.nix.
usage() {
  echo 'Usage: agent-desktop-view HOST NAME [--control]'
  echo 'View an existing Linux agent desktop. Use --control for keyboard and pointer input.'
}
fail() {
  echo "agent-desktop-view: $*" >&2; exit 1
}
if [[ $# == 1 && $1 == --help ]]; then
  usage; exit 0
fi
if [[ $# != 2 && ($# != 3 || $3 != --control) ]]; then
  usage >&2; exit 2
fi
host=$1
name=$2
valid_target() {
  local LC_ALL=C
  [[ $host =~ ^[a-z0-9][a-z0-9._-]{0,62}$ && $name =~ ^[a-z][a-z0-9-]{0,23}$ ]]
}
valid_target || {
  usage >&2; exit 2
}
[[ -x $viewer ]] || fail 'TigerVNC is missing from the selected desktop profile'
view_only=1
if [[ ${3-} == --control ]]; then view_only=0; fi

# A short path avoids the Darwin Unix socket path limit. Never share the
# interactive shell's control master or create a network-facing VNC listener.
umask 077
work=$(mktemp -d /tmp/agent-view.XXXXXXXXXX)
mux="$work/ssh"
socket="$work/view.sock"
cleanup() {
  if [[ -e $mux ]]; then
    "$ssh" -F /dev/null -S "$mux" -O exit "$host" >/dev/null 2>&1 ||
      echo 'SSH cleanup failed. The private master expires after 30 idle seconds.' >&2
  fi
  rm -rf -- "$work"
}
trap cleanup EXIT
trap 'exit 129' HUP
trap 'exit 130' INT
trap 'exit 143' TERM

# Resolve exactly one named session using the same connection that will
# carry the stream. Fail closed on shell banners and unrelated paths.
remote=$("$ssh" -T -M -S "$mux" -o ControlPersist=30 -o StrictHostKeyChecking=yes \
  -o ForwardAgent=no -o ForwardX11=no -o ClearAllForwardings=yes \
  -o StreamLocalBindMask=0177 "$host" agent-desktop socket "$name") ||
  fail 'Could not resolve the desktop. Check SSH and agent-desktop status on the host.'
[[ $remote =~ ^/run/user/[0-9]+/agent-desktop/"$name"/vnc\.sock$ ]] ||
  fail 'The host did not return the expected private desktop socket'
# The connection already has the user's SSH policy. Only the exact local
# control request should be sent here, without any configured extra forwards.
"$ssh" -F /dev/null -S "$mux" -O forward -L "$socket:$remote" "$host" ||
  fail 'SSH could not forward the private socket. Check stream-local forwarding support.'

# Do not import a saved viewer profile, password, history, or clipboard.
viewer_env=(PATH="$viewerPath" HOME="$work" TMPDIR="$work" XDG_CONFIG_HOME="$work/config"
  XDG_CACHE_HOME="$work/cache" XDG_DATA_HOME="$work/data" XDG_STATE_HOME="$work/state")
# Only display access and locale cross into the viewer. Keep the normal
# login environment for SSH, including its local agent and authentication.
allowed=(USER LOGNAME LANG LC_ALL LC_CTYPE LC_MESSAGES)
set -- -Shared=1 -ViewOnly="$view_only" -SendClipboard=0 -AcceptClipboard=0 \
  -RemoteResize=0 -ReconnectOnError=0 -Listen=0 -SecurityTypes=None
if [[ $linux == true ]]; then
  # X11's primary selection is separate from the clipboard. These flags
  # are not present in the macOS build of TigerVNC.
  set -- "$@" -SetPrimary=0 -SendPrimary=0
  allowed+=(XDG_RUNTIME_DIR WAYLAND_DISPLAY DISPLAY)
  if [[ -n ${DISPLAY-} ]]; then
    # Xlib normally resolves this via HOME. Keep the original path local.
    viewer_env+=("XAUTHORITY=${XAUTHORITY:-$HOME/.Xauthority}")
  fi
fi
for key in "${allowed[@]}"; do
  if [[ -n ${!key-} ]]; then viewer_env+=("$key=${!key}"); fi
done
env -i "${viewer_env[@]}" "$viewer" "$@" "$socket"
