#!/usr/bin/env bash
# No network, installs or real bearer/identity material needed.
set -euo pipefail
tool=${1:?provide the built workstation-mac-apps command}
temp=$(mktemp -d)
trap 'rm -rf -- "$temp"' EXIT
"$tool" json | jq -e 'has("drive") and has("etcher") and has("steam")' >/dev/null
"$tool" list | grep -E '^ollama[[:space:]]+0\.' >/dev/null
"$tool" paths unity-editor >"$temp/unity"
grep -Fq $'alternative\t/Applications/Unity/Unity-' "$temp/unity"
grep -Fq $'primary\t/Applications/Unity/Hub/Editor/' "$temp/unity"
HOME="$temp" "$tool" paths instantview | grep -Fq "$temp/Library/Application Support/InstantView/macOS InstantView.app"
"$tool" prerequisites etcher >/dev/null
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
rejected 2 check-all unexpected
rejected 2 receipt missing-key
rejected 1 receipt steam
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
rejected 1 choices fl-studio "$temp/Install FL Studio.pkg"
# Refuse to trust a package by filename alone, on either channel.
pkg=$("$tool" json | jq -er '."unity-editor".pkg')
cp "$temp/example.zip" "$temp/$pkg"
rejected 1 installer unity-editor "$temp/$pkg"
rejected 1 verify unity-editor "$temp/$pkg"
rejected 1 choices unity-editor "$temp/Install FL Studio.pkg"

# Exercise inventory failures against an isolated manifest. The production
# binary never accepts a mutable manifest override.
fixture="$temp/fixture"
"$tool" json | jq '{sample:(.instantview | .name="Example Absent Application"),
  example:(.etcher | .name="Another Absent Application")}' >"$temp/pins.json"
{
  printf '#!%s\nset -euo pipefail\nreadonly manifest=%q\n' "$BASH" "$temp/pins.json"
  cat "$(dirname "$0")/portfolio.sh"
} >"$fixture"
chmod 700 "$fixture"
tool="$fixture"
export HOME="$temp"
rejected 1 check-all
jq -e 'length == 3 and ([.[]|select(.ok == false)]|length) == 2
  and all(.[]; .verified == false)' "$temp/check" >/dev/null
mkdir -p "$HOME/Library/Application Support/InstantView"
ln -s "$temp/unsigned.app" "$HOME/Library/Application Support/InstantView/macOS InstantView.app"
rejected 1 check-all
jq -e 'all(.[]; .ok == false) and any(.[]; .role == "secondary" and .exists and
  (.error | contains("linked app")))' "$temp/check" >/dev/null
sample="$HOME/Library/Application Support/InstantView/macOS InstantView.app"
unlink "$sample"
mkdir -p "$sample/Contents"
mkfifo "$sample/Contents/Info.plist"
rejected 1 check-all
jq -e 'any(.[]; .role == "secondary" and (.error | contains("nonregular")))' "$temp/check" >/dev/null
printf 'Checked listing, invalid keys, integrity mismatch, occupied destinations and invalid app roots.\n'
