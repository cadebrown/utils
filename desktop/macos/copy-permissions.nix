# Home Manager's copy step probes application access. Keep that preflight,
# but never attempt a category-wide reset when consent is missing.
{ config, lib, ... }:
let
  cfg = config.targets.darwin.copyApps;
  folder = "${config.home.homeDirectory}/${cfg.directory}";
in {
  targets.darwin.copyApps.enableChecks = false;
  home.activation.checkAppManagementPermission = lib.mkIf cfg.enable (
    lib.hm.dag.entryBefore [ "writeBoundary" "copyApps" ] ''
      target=${lib.escapeShellArg folder}
      if [ -L "$target" ]; then
        echo "Review the previous application directory link before switching." >&2
        exit 1
      fi
      for app in "$target"/*.app; do
        [ -d "$app" ] || continue
        if [ -L "$app" ]; then
          echo "Cannot check a linked app bundle: $app" >&2
          exit 1
        fi
        if [ -n "''${DRY_RUN-}" ]; then
          echo "App Management permission is unverified in a dry run." >&2
          break
        fi
        if ! probe=$(/usr/bin/mktemp "$app/.permission-probe.XXXXXXXX"); then
          echo "App Management denied. Grant access to the invoking terminal and retry." >&2
          exit 1
        fi
        /bin/rm -- "$probe" || exit 1
      done
    ''
  );
}
