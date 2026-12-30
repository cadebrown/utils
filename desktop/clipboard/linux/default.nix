{ pkgs, maxItems ? 1000, hours ? 72, ... }:
let
  inherit (pkgs) lib;
  header = "var hours = ${toString hours}; var itemLimit = ${toString maxItems};\n";
  script = path: lib.escapeShellArg (header + builtins.readFile path + "\nvoid 0");
  client = pkgs.writeShellApplication {
    name = "workstation-clipboard";
    runtimeInputs = [ pkgs.copyq pkgs.coreutils ];
    text = ''
      umask 077
      q() { copyq --session=workstation "$@"; }
      prune() { q eval ${script ./prune.js}; }
      case "''${1:-}" in
        serve) exec copyq --session=workstation ;;
        configure)
          for _ in {1..50}; do
            if q eval 'void 0' >/dev/null 2>&1; then
              q eval ${script ./configure.js}
              prune
              exit 0
            fi
            sleep 0.2
          done
          echo "CopyQ did not start" >&2
          exit 1 ;;
        prune) prune ;;
        toggle) prune; q toggle ;;
        pause) q disable ;;
        resume) q enable ;;
        purge) q eval "ItemSelection(config('clipboard_tab')).selectAll().removeAll(); void 0" ;;
        *) echo 'Usage: workstation-clipboard toggle|pause|resume|purge' >&2; exit 2 ;;
      esac
    '';
  };
  cmd = lib.getExe client;
in
assert builtins.isInt maxItems && maxItems > 0 && maxItems <= 1000;
assert builtins.isInt hours && hours > 0 && hours <= 72;
{
  packages = [ client pkgs.copyq ];
  command = cmd;
  homeManager = { ... }: {
    systemd.user = {
      services.workstation-clipboard = {
        Unit = { Description = "Private local clipboard history"; PartOf = [ "graphical-session.target" ]; };
        Service = {
          ExecStart = "${cmd} serve";
          ExecStartPost = "${cmd} configure";
          Environment = [ "QT_QPA_PLATFORM=wayland" ];
          Restart = "on-failure";
          RestartSec = 5;
          UMask = "0077";
        };
        Install.WantedBy = [ "graphical-session.target" ];
      };
      services.workstation-clipboard-expire = {
        Unit = {
          Description = "Expire local clipboard entries";
          Requisite = [ "workstation-clipboard.service" ];
          After = [ "workstation-clipboard.service" ];
        };
        Service = { Type = "oneshot"; ExecStart = "${cmd} prune"; };
      };
      timers.workstation-clipboard-expire = {
        Unit.PartOf = [ "graphical-session.target" ];
        Timer = { OnActiveSec = "1min"; OnUnitActiveSec = "5min"; };
        Install.WantedBy = [ "graphical-session.target" ];
      };
    };
  };
}
