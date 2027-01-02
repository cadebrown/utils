#!/usr/bin/env bash
# Test the exact launcher logic with file-only stand-ins. No SSH, listeners,
# desktops, account state or production viewer processes are involved.
set -euo pipefail
dir=$(cd "$(dirname "$0")" && pwd)
fixture=$(mktemp -d)
trap 'rm -rf -- "$fixture"' EXIT
export fixture
export HOME="$fixture/empty home"
mkdir "$HOME"
export VNC_PASSWORD=synthetic VNC_USERNAME=synthetic
export SSH_AUTH_SOCK="$fixture/ssh-agent" SAMPLE_PROVIDER_TOKEN=synthetic
export DBUS_SESSION_BUS_ADDRESS=synthetic
viewerPath="$(dirname "$(command -v bash)"):$(dirname "$(command -v cat)")"
export viewerPath
export LC_ALL=C
export XDG_RUNTIME_DIR="$fixture/runtime" WAYLAND_DISPLAY=wayland-example
export XDG_CONFIG_HOME="$HOME/config" XDG_CACHE_HOME="$HOME/cache"
export XDG_DATA_HOME="$HOME/data" XDG_STATE_HOME="$HOME/state"
export DISPLAY=:123
unset XAUTHORITY
export linux=false

cat >"$fixture/ssh" <<'MOCK'
#!/usr/bin/env bash
set -euo pipefail
[[ $HOME == "$fixture/empty home" && $XDG_CONFIG_HOME == "$HOME/config" ]]
[[ $SSH_AUTH_SOCK == "$fixture/ssh-agent" && $SAMPLE_PROVIDER_TOKEN == synthetic ]]
[[ $VNC_PASSWORD == synthetic && $DBUS_SESSION_BUS_ADDRESS == synthetic ]]
if [[ $1 == -T ]]; then
  [[ $2 == -M && $3 == -S && $4 == /tmp/agent-view.*/ssh ]]
  echo "$4" > "$fixture/control"
  : > "$4"
  echo lookup >>"$fixture/log"
  shift 4
  [[ $* == '-o ControlPersist=30 -o StrictHostKeyChecking=yes -o ForwardAgent=no -o ForwardX11=no -o ClearAllForwardings=yes -o StreamLocalBindMask=0177 example agent-desktop socket demo' ]]
  case $mode in
    wrong) echo /run/user/1000/agent-desktop/other/vnc.sock ;;
    banner) echo 'unexpected startup output'; echo /run/user/1000/agent-desktop/demo/vnc.sock ;;
    failure) exit 7 ;;
    *) echo /run/user/1000/agent-desktop/demo/vnc.sock ;;
  esac
  exit 0
fi
mux=$(cat "$fixture/control")
[[ $* == "-F /dev/null -S $mux -O "* && -f $mux ]]
case $6 in
  forward)
    [[ $# == 9 && $7 == -L && $8 == "${mux%/*}/view.sock:/run/user/1000/agent-desktop/demo/vnc.sock" && $9 == example ]]
    echo forward >>"$fixture/log"
    [[ $mode != forwarding-denied ]] ;;
  exit)
    [[ $# == 7 && $7 == example ]]
    echo close >>"$fixture/log" ;;
  *) exit 9 ;;
esac
MOCK
cat >"$fixture/viewer with spaces" <<'MOCK'
#!/usr/bin/env bash
set -euo pipefail
[[ -z ${VNC_USERNAME+x} && -z ${VNC_PASSWORD+x} && -z ${SSH_AUTH_SOCK+x} ]]
[[ -z ${SAMPLE_PROVIDER_TOKEN+x} && -z ${DBUS_SESSION_BUS_ADDRESS+x} ]]
[[ -z ${fixture+x} && -z ${mode+x} && -z ${linux+x} && -z ${viewerPath+x} ]]
fixture=${0%/*}
read -r mode linux <"$fixture/case"
[[ $PATH == "$(cat "$fixture/path")" && $TMPDIR == "$HOME" && $LC_ALL == C ]]
[[ $HOME/ssh == "$(cat "$fixture/control")" && $XDG_CONFIG_HOME == "$HOME/config" ]]
[[ $XDG_DATA_HOME == "$HOME/data" && $XDG_STATE_HOME == "$HOME/state" && $XDG_CACHE_HOME == "$HOME/cache" ]]
selection=
if [[ $linux == true ]]; then
  [[ $XDG_RUNTIME_DIR == "$fixture/runtime" && $WAYLAND_DISPLAY == wayland-example ]]
  selection=" -SetPrimary=0 -SendPrimary=0"
  if [[ $mode == explicit ]]; then
    [[ $XAUTHORITY == "$fixture/auth" ]]
  elif [[ $mode == wayland ]]; then
    [[ -z ${XAUTHORITY+x} && -z ${DISPLAY+x} ]]
  else
    [[ $XAUTHORITY == "$fixture/empty home/.Xauthority" && $DISPLAY == :123 ]]
  fi
else
  [[ -z ${XDG_RUNTIME_DIR+x} && -z ${WAYLAND_DISPLAY+x} && -z ${DISPLAY+x} && -z ${XAUTHORITY+x} ]]
fi
expected=1
if [[ $mode == control ]]; then expected=0; fi
[[ $* == "-Shared=1 -ViewOnly=$expected -SendClipboard=0 -AcceptClipboard=0 -RemoteResize=0 -ReconnectOnError=0 -Listen=0 -SecurityTypes=None$selection $HOME/view.sock" ]]
echo viewer >>"$fixture/log"
if [[ $mode == viewer-failed ]]; then exit 8; fi
MOCK
chmod 700 "$fixture/ssh" "$fixture/viewer with spaces"
check() {
  local expected=$1 order=$2 mode=$3 status=0
  export mode
  echo "$mode $linux" >"$fixture/case"
  echo "$viewerPath" >"$fixture/path"
  shift 3
  : >"$fixture/log"
  rm -f -- "$fixture/control"
  ssh="$fixture/ssh" viewer="$fixture/viewer with spaces" \
    bash -euo pipefail "$dir/view.sh" "$@" >"$fixture/stdout" 2>"$fixture/stderr" || status=$?
  if [[ $status != "$expected" || $(paste -sd, "$fixture/log") != "$order" ]]; then
    cat "$fixture/stderr" "$fixture/log" >&2
    echo "Failed $mode with status $status" >&2
    exit 1
  fi
  if [[ -f $fixture/control ]]; then
    local mux
    mux=$(cat "$fixture/control")
    [[ ! -e ${mux%/*} ]]
  fi
}
check 0 '' help --help
check 2 '' no-args
check 2 '' short example
check 2 '' option -oProxyCommand=invalid demo
check 2 '' syntax example 'demo;echo'
check 2 '' traversal example '../demo'
check 2 '' unknown example demo --bogus
check 0 lookup,forward,viewer,close watch example demo
: >"$HOME/existing"
check 0 lookup,forward,viewer,close control example demo --control
[[ -f $HOME/existing ]]
check 1 lookup,close failure example demo
check 1 lookup,close wrong example demo
check 1 lookup,close banner example demo
check 1 lookup,forward,close forwarding-denied example demo
check 8 lookup,forward,viewer,close viewer-failed example demo
export linux=true
check 0 lookup,forward,viewer,close watch example demo
check 0 lookup,forward,viewer,close control example demo --control
XAUTHORITY="$fixture/auth" check 0 lookup,forward,viewer,close explicit example demo
DISPLAY="" check 0 lookup,forward,viewer,close wayland example demo
check 1 lookup,forward,close forwarding-denied example demo
check 8 lookup,forward,viewer,close viewer-failed example demo
echo 'Passed view-only, control, invalid inputs, SSH failures, viewer failure and cleanup.'
