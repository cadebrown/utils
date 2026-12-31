# This imports the same derivation as the research group. A host can select
# that group without running a server or changing a single client.
{
  pkgs,
  enable ? false,
  address ? "127.0.0.1",
  port ? 8181,
  index ? "index",
  legacyLabel ? null,
}:
let
  inherit (pkgs) lib;
  mac = pkgs.stdenv.hostPlatform.isDarwin;
  package = import ../../development/groups/scholar/qmd.nix { inherit pkgs; };
  valid = value: builtins.isString value
    && builtins.match "[A-Za-z0-9][A-Za-z0-9_.-]{0,126}" value != null;
  command = import ./command.nix {
    inherit lib index address port;
    executable = lib.getExe package;
    env = "${pkgs.coreutils}/bin/env";
    path = lib.makeBinPath [ pkgs.coreutils ];
    empty = pkgs.emptyDirectory;
  };
  start = pkgs.writeShellScript "setup-qmd" command;
in
assert builtins.isBool enable;
assert valid index;
assert builtins.elem address [ "127.0.0.1" "::1" ];
assert builtins.isInt port && port >= 1024 && port <= 65535;
assert legacyLabel == null || (mac && valid legacyLabel && legacyLabel != "org.nix-community.home.setup-qmd");
if !enable then {} else
{ config, lib, ... }: {
  assertions = [ {
    assertion = builtins.elem package config.home.packages;
    message = "Select the research group’s pinned QMD for the local MCP service.";
  } ];

  # Home Manager must not install a parallel owner of the same index.
  home.activation.checkPreviousQmd = lib.mkIf (legacyLabel != null)
    (lib.hm.dag.entryBefore [ "writeBoundary" ] (import ./guard.nix {
      inherit lib legacyLabel;
      launchctl = "/bin/launchctl";
    }));

  launchd.agents.setup-qmd = lib.mkIf mac {
    enable = true;
    domain = "gui";
    config = {
      ProgramArguments = [ (toString start) ];
      RunAtLoad = true;
      KeepAlive = { SuccessfulExit = false; Crashed = true; };
      ThrottleInterval = 30;
      ProcessType = "Background";
    };
  };
  systemd.user.services.setup-qmd = lib.mkIf pkgs.stdenv.hostPlatform.isLinux {
    Unit.Description = "Serve the selected local QMD index";
    Service = {
      ExecStart = toString start;
      Restart = "on-failure";
      RestartSec = 30;
      UMask = "0077";
      Nice = 10;
      # Avoid keeping request details in the journal.
      StandardOutput = "null";
      StandardError = "null";
    };
    Install.WantedBy = [ "default.target" ];
  };
}
