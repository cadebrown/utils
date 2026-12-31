#!/usr/bin/env bash
# No network, installs or real bearer/identity material needed.
set -euo pipefail
tool=${1:?provide the built workstation-mac-apps command}
temp=$(mktemp -d)
trap 'rm -rf -- "$temp"' EXIT
"$tool" json | jq -e 'has("drive") and has("etcher") and has("steam")' >/dev/null
"$tool" list | grep -E '^ollama[[:space:]]+0\.' >/dev/null
rejected() {
  local expected=$1 result=0
  shift
  "$tool" "$@" >"$temp/check" 2>&1 || result=$?
  [[ $result == "$expected" ]] || {
    printf 'Expected exit %s, got %s\n' "$expected" "$result" >&2
    exit 1
  }
}
rejected 2 unknown
rejected 2 check unknown
rejected 2 json extra
rejected 1 check drive "$temp/absent.app"
printf 'untrusted bytes' > "$temp/example.zip"
ln -s "$temp/example.zip" "$temp/link.zip"
rejected 1 verify ollama "$temp/link.zip"
rejected 1 verify ollama "$temp/example.zip"
rejected 1 fetch ollama "$temp"
rejected 1 fetch ollama relative
mkdir "$temp/unsigned.app"
ln -s "$temp/unsigned.app" "$temp/linked.app"
rejected 1 check steam "$temp/linked.app"
rejected 1 check steam "$temp/unsigned.app"
rejected 1 installer steam "$temp/unsigned.app"
rejected 1 installer cinema4d "$temp/unsigned.app"
rejected 1 installer fl-studio "$temp/example.zip"
printf 'invalid package' > "$temp/Install FL Studio.pkg"
rejected 1 installer fl-studio "$temp/Install FL Studio.pkg"
printf 'Checked listing, invalid keys, integrity mismatch, occupied destinations and invalid app roots.\n'
