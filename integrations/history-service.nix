{ lib, pkgs, history }:
let
  # The service must never inherit an interactive shell's sync or embedding
  # credentials. The user's own Memex CLI still has its ordinary environment.
  start = pkgs.writeShellScript "setup-history" (import ./history-command.nix {
    inherit lib history;
    executable = lib.getExe history.package;
    env = "${pkgs.coreutils}/bin/env";
    path = lib.makeBinPath [ pkgs.coreutils ];
  });
in
{
  launchd.agents.setup-history = lib.mkIf (history.enabled && pkgs.stdenv.hostPlatform.isDarwin) {
    enable = true;
    config = {
      ProgramArguments = [ (toString start) ];
      RunAtLoad = true;
      KeepAlive.SuccessfulExit = false;
      ThrottleInterval = 60;
      ProcessType = "Background";
    };
  };
  systemd.user.services.setup-history = lib.mkIf (history.enabled && pkgs.stdenv.hostPlatform.isLinux) {
    Unit.Description = "Index local agent history with Memex";
    Service = {
      ExecStart = toString start;
      Restart = "on-failure";
      RestartSec = 60;
      Nice = 10;
      UMask = "0077";
    };
    Install.WantedBy = [ "default.target" ];
  };
}
