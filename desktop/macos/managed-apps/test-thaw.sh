#!/bin/bash
# Inspect the signed release without running the app, updater or login helper.
set -euo pipefail
if [[ $# != 1 || ! -f "$1/Contents/Info.plist" ]]; then
  echo 'Usage: bash test-thaw.sh PATH_TO_THAW_APP' >&2
  exit 2
fi
app=$1
plist=$app/Contents/Info.plist
for field in CFBundleShortVersionString:3.0.2 CFBundleVersion:136 CFBundleIdentifier:com.stonerl.Thaw LSMinimumSystemVersion:27.0; do
  if [[ "$(/usr/bin/plutil -extract "${field%:*}" raw -o - "$plist")" != "${field#*:}" ]]; then
    echo "Unexpected Thaw bundle field: ${field%:*}" >&2
    exit 1
  fi
done
requirement='anchor apple generic and identifier "com.stonerl.Thaw" and certificate leaf[subject.OU] = "456BPWQ6U5" and certificate 1[field.1.2.840.113635.100.6.2.6] exists and certificate leaf[field.1.2.840.113635.100.6.1.13] exists'
/usr/bin/codesign --verify --deep --strict --all-architectures -R "=$requirement" "$app"
/usr/bin/codesign --display --arch arm64 "$app" 2>/dev/null
test -x "$app/Contents/MacOS/Thaw"
echo 'Verified Thaw 3.0.2 (136), arm64, macOS 27 and nested signatures'
