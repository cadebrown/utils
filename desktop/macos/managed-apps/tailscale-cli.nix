{ pkgs, executable ? "/Applications/Tailscale.app/Contents/MacOS/Tailscale" }:
assert pkgs.lib.hasPrefix "/" executable;
pkgs.writeShellScript "tailscale" ''
  app=${pkgs.lib.escapeShellArg executable}
  if [[ ! -f "$app" || ! -x "$app" ]]; then
    echo "Tailscale.app is unavailable in /Applications. Review the standalone installer." >&2
    exit 127
  fi
  export TAILSCALE_BE_CLI=1
  exec "$app" "$@"
''
