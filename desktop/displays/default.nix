# Opt-in niri workspace grouping. The niri config must define named workspaces 1–9.
{ pkgs, outputs ? [ ], ... }:
let
  lib = pkgs.lib;
  args = lib.concatMapStringsSep " " (name: "--output ${lib.escapeShellArg name}") outputs;
  package = pkgs.writeShellApplication {
    name = "niri-displays";
    text = ''exec ${lib.getExe pkgs.python3} ${./niri-displays.py} ${args} "$@"'';
  };
in {
  packages = [ package ];
  files = { };
  homeManager = { ... }: {
    home.packages = [ package ];
    systemd.user.services.niri-displays = {
      Unit = {
        Description = "Group numbered niri workspaces by active display";
        After = [ "graphical-session.target" ];
        PartOf = [ "graphical-session.target" ];
      };
      Service = {
        ExecStart = lib.getExe package;
        Restart = "on-failure";
        RestartSec = 3;
      };
      Install.WantedBy = [ "graphical-session.target" ];
    };
  };
}
