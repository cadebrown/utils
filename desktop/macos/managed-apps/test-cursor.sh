#!/bin/bash
# Static checks only. Running the editor's launcher can start an update.
set -euo pipefail
if [[ $# != 2 || -z "$2" || ! -d "$1/Contents" ]]; then
  echo 'Usage: bash test-cursor.sh APP EXPECTED_VERSION' >&2
  exit 2
fi
contents="$1/Contents"
plist="$contents/Info.plist"
check_info() {
  if [[ "$(/usr/bin/plutil -extract "$1" raw -o - "$plist")" != "$2" ]]; then
    echo "Unexpected $1 in Grok Build bundle" >&2
    exit 1
  fi
}
check_info CFBundleShortVersionString "$2"
check_info CFBundleIdentifier com.todesktop.230313mzl4w4u92
check_info CFBundleExecutable Cursor
/usr/bin/lipo "$contents/MacOS/Cursor" -verify_arch arm64
for path in MacOS/Cursor Resources/app/bin/cursor Resources/app/bin/grok-build Resources/app/node_modules/@cursor/ripgrep-darwin-arm64/bin/rg; do
  if [[ ! -x "$contents/$path" ]]; then
    echo "Missing executable $path" >&2
    exit 1
  fi
done
cmp "$contents/Resources/app/bin/cursor" "$contents/Resources/app/bin/grok-build" || exit 1
/usr/bin/codesign --verify --deep --strict -R '=anchor apple generic and certificate leaf[subject.OU] = "VDXQ22DGB9"' "$1"
echo "Verified Grok Build $2 for Apple silicon"
