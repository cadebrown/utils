# Run with nix-instantiate --eval --strict --arg pkgs 'import <nixpkgs> { system = "aarch64-darwin"; }' --arg hm /path/to/home-manager tests.nix
{ pkgs, hm }:
let
  eval = apps: import (hm + "/modules") {
    inherit pkgs;
    configuration = {
      imports = [ (import ./. { inherit pkgs apps; }) ];
      home.username = "example";
      home.homeDirectory = "/Users/example";
      home.stateVersion = "25.11";
      targets.darwin.copyApps.directory = "Applications/Managed";
    };
  };
  c = (eval [ "Example.app" "Other Tool.app" "OmniWM.app" ]).config;
  agent = c.launchd.agents.startup-Example;
  invalid = apps: !(builtins.tryEval (builtins.deepSeq (builtins.attrNames (eval apps).config.launchd.agents) true)).success;
in
assert agent.enable && agent.domain == "gui";
assert agent.config.ProgramArguments == [ "/usr/bin/open" "-g" "-j" "/Users/example/Applications/Managed/Example.app" ];
assert c.launchd.agents.startup-OmniWM.config.ProgramArguments ==
  [ "/usr/bin/open" "-g" "/Users/example/Applications/Managed/OmniWM.app" ];
assert agent.config.RunAtLoad && !agent.config.KeepAlive && agent.config.LimitLoadToSessionType == "Aqua";
assert (eval [ ]).config.launchd.agents == { };
assert invalid [ "../Example.app" ];
assert invalid [ "Example.app" "Example.app" ];
assert invalid [ 1 ];
assert builtins.elem "writeBoundary" c.home.activation.guardRunningCopiedApps.before;
assert builtins.elem "copyApps" c.home.activation.guardRunningCopiedApps.before;
assert pkgs.lib.hasInfix "/bin/ps " c.home.activation.guardRunningCopiedApps.data;
assert pkgs.lib.hasInfix "-guard.sh" c.home.activation.guardRunningCopiedApps.data;
true
