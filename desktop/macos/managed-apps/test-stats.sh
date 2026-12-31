#!/bin/bash
# Static checks only. Never invoke the app, helpers or installer scripts.
set -euo pipefail
if [[ $# != 1 || ! -f "$1/Contents/Info.plist" ]]; then
  echo 'Usage: bash test-stats.sh PATH_TO_STATS_APP' >&2
  exit 2
fi
app=$1
# Check the package output when supplied. An installed app by itself
# cannot tell us which tools the package added to PATH.
if [[ $app == */Applications/Stats.app ]]; then
  root=${app%/Applications/Stats.app}
  if [[ -f "$root/share/licenses/stats/LICENSE" && ( -e "$root/bin/stats" || -L "$root/bin/stats" ) ]]; then
    echo 'Stats must not expose a separate store launcher' >&2
    exit 1
  fi
fi
contents="$app/Contents"
plist="$contents/Info.plist"

verify_identity() {
  local path=$1 identifier=$2
  local requirement='anchor apple generic and certificate leaf[subject.OU] = "RP2S87B72W" and certificate 1[field.1.2.840.113635.100.6.2.6] exists and certificate leaf[field.1.2.840.113635.100.6.1.13] exists'
  /usr/bin/codesign --verify --deep --strict --all-architectures \
    -R "=$requirement and identifier \"$identifier\"" "$path"
  /usr/bin/codesign --display --arch arm64 "$path" 2>/dev/null
}

check_info() {
  if [[ "$(/usr/bin/plutil -extract "$1" raw -o - "$plist")" != "$2" ]]; then
    echo "Unexpected $1 in Stats bundle" >&2
    exit 1
  fi
}

verify_identity "$app" eu.exelban.Stats
check_info CFBundleIdentifier eu.exelban.Stats
check_info CFBundleExecutable Stats
check_info CFBundleShortVersionString 3.1.6
check_info CFBundleVersion 863
check_info TeamId RP2S87B72W
test -x "$contents/MacOS/Stats"
for key in NSBluetoothAlwaysUsageDescription NSLocationWhenInUseUsageDescription; do
  test -n "$(/usr/bin/plutil -extract "$key" raw -o - "$plist")"
done

# These are the widget names selected by the shared menu bar configuration.
for pair in CPU:mini GPU:mini RAM:mini Disk:speed Net:speed Sensors:sensors Battery:battery Bluetooth:sensors; do
  config="$contents/Frameworks/${pair%:*}.framework/Resources/config.plist"
  /usr/bin/plutil -extract "Widgets.${pair#*:}" xml1 -o - "$config" >/dev/null
done
verify_identity "$contents/PlugIns/WidgetsExtension.appex" eu.exelban.Stats.Widgets
verify_identity "$contents/Library/LoginItems/LaunchAtLogin.app" eu.exelban.Stats.LaunchAtLogin
verify_identity "$contents/Library/LaunchServices/eu.exelban.Stats.SMC.Helper" eu.exelban.Stats.SMC.Helper
echo "Verified signed Stats 3.1.6 (863), arm64, eight menu widgets and nested code"
