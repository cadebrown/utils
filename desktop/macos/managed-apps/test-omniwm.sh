#!/bin/bash
# Check a Nix output without starting the app or contacting an IPC session.
set -euo pipefail
if [[ $# != 1 || ! -d "$1/Applications/OmniWM.app" ]]; then
  echo 'Usage: bash test-omniwm.sh PACKAGE_OUTPUT' >&2
  exit 2
fi
out=$1
app="$out/Applications/OmniWM.app"
resources="$app/Contents/Resources/OmniWM_OmniWM.bundle/Contents/Resources"
for program in OmniWM omniwmctl; do
  if [[ ! -x "$out/bin/$program" || ! "$out/bin/$program" -ef "$app/Contents/MacOS/$program" ]]; then
    echo "Expected $program from the same signed bundle" >&2
    exit 1
  fi
done

check_info() {
  if [[ "$(/usr/bin/plutil -extract "$1" raw -o - "$app/Contents/Info.plist")" != "$2" ]]; then
    echo "Unexpected $1 in OmniWM bundle" >&2
    exit 1
  fi
}

verify_identity() {
  local target=$1 identifier=$2
  local requirement='anchor apple generic and certificate leaf[subject.OU] = "VF8LDJRGFM" and certificate 1[field.1.2.840.113635.100.6.2.6] exists and certificate leaf[field.1.2.840.113635.100.6.1.13] exists'
  /usr/bin/codesign --verify --deep --strict --all-architectures \
    -R "=$requirement and identifier \"$identifier\"" "$target"
  /usr/bin/codesign --display --arch arm64 "$target" 2>/dev/null
}

verify_identity "$app" com.barut.OmniWM
verify_identity "$app/Contents/MacOS/omniwmctl" omniwmctl
check_info CFBundleIdentifier com.barut.OmniWM
check_info CFBundleExecutable OmniWM
check_info CFBundleShortVersionString 0.9.7
check_info CFBundleVersion 93
check_info OMNIWMGitHash b55dc8779
check_info LSMinimumSystemVersion 26.0

# Match the exact configuration declarations reviewed in tag v0.9.7.
digest=$(/usr/bin/shasum -a 256 "$resources/omniwm-config.d.luau")
[[ "${digest%% *}" == 4bb7ffe0f3efae104e93359910e2205dc3687d4164e497db99146ffc66e55871 ]] || {
  echo "OmniWM configuration declarations changed" >&2
  exit 1
}
echo "Verified signed OmniWM 0.9.7 (93), bundled arm64 client and Luau declarations"
