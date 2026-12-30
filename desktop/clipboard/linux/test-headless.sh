#!/usr/bin/env bash
# Invoke through the sandboxed derivation, never in a desktop session.
set -euo pipefail
[[ ${SETUP_VIRTUAL_DISPLAY:-} == 1 && $HOME == "$TMPDIR/home" && ${QT_QPA_PLATFORM:-} == xcb ]] || exit 2
# Emit only synthetic test names and step numbers on failure.
trap 'echo "Clipboard fixture failed at line $LINENO" >&2' ERR
workstation-clipboard serve &
server=$!
q() { copyq --session=workstation "$@"; }
trap 'q exit || kill "$server"' EXIT
workstation-clipboard configure
[[ $(q config maxitems) == 3 ]]
[[ $(q config activate_pastes) == false ]]
workstation-clipboard configure
[[ $(q eval 'print(commands().filter(function(c) {return c.name === "Workstation capture date"}).length)') == 1 ]]
printf 'example clip' | xclip -selection clipboard
for i in {1..50}; do
  if [[ $(q count) == 1 ]]; then break; fi
  sleep .1
done
[[ $(q count) == 1 && $(q read 0) == 'example clip' ]]
workstation-clipboard prune
[[ $(q count) == 1 ]]
q change 0 application/x-copyq-user-workstation-ms 1
workstation-clipboard prune
[[ $(q count) == 0 ]]
workstation-clipboard pause
[[ $(q eval 'print(monitoring())') == false ]]
workstation-clipboard resume
[[ $(q eval 'print(monitoring())') == true ]]
q add 'another example'
workstation-clipboard purge
[[ $(q count) == 0 ]]
