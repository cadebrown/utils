# Reject an existing owner even if its process happens to be idle. Never
# unload, rewrite or remove the previous service as an activation side effect.
{ lib, launchctl, legacyLabel }:
''
  previousQmd=${lib.escapeShellArg legacyLabel}
  previousQmdPlist="$HOME/Library/LaunchAgents/$previousQmd.plist"
  if [ -e "$previousQmdPlist" ] || [ -L "$previousQmdPlist" ] ||
      ${lib.escapeShellArg launchctl} print "gui/$UID/$previousQmd" >/dev/null 2>&1 ||
      ${lib.escapeShellArg launchctl} print "user/$UID/$previousQmd" >/dev/null 2>&1; then
    echo "The previous QMD launch agent still exists. Review the handoff first." >&2
    exit 1
  fi
''
