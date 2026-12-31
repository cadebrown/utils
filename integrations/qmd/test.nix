# Pass hm for full Home Manager option validation in a consumer.
{ pkgs, hm ? null }:
let
  inherit (pkgs) lib;
  mac = pkgs.stdenv.hostPlatform.isDarwin;
  module = args: import ./. ({ inherit pkgs; enable = true; } // args);
  bad = args: !(builtins.tryEval (module args)).success;
  selection = {
    index = "manual-1";
    address = "::1";
    port = 18181;
  } // lib.optionalAttrs mac { legacyLabel = "example.old-qmd"; };
  package = import ../../development/groups/scholar/qmd.nix { inherit pkgs; };
  usesPinnedCli = packages: (builtins.head ((module selection) {
    inherit lib;
    config.home = { inherit packages; };
  }).assertions).assertion;
  withHome = import (hm + "/modules") {
    inherit pkgs;
    configuration = {
      imports = [ (module selection) ];
      home = {
        username = "example";
        homeDirectory = (if mac then "/Users/" else "/home/") + "example";
        stateVersion = "25.11";
        packages = [ package ];
      };
    };
  };
  config = withHome.config;
  agent = config.launchd.agents.setup-qmd;
  service = config.systemd.user.services.setup-qmd;
  activation = config.home.activation.checkPreviousQmd;
  stub = {
    inherit lib;
    executable = "/example/bin/qmd";
    path = "/example/bin";
    env = "/example/bin/env";
    empty = "/example/empty";
    inherit (selection) index address port;
  };
  invocation = import ./command.nix stub;
in
assert import ./. { inherit pkgs; } == {};
assert usesPinnedCli [ package ] && !(usesPinnedCli []) && !(usesPinnedCli [ pkgs.coreutils ]);
assert bad { enable = 1; } && bad { index = ""; } && bad { index = "../private"; };
assert bad { address = "0.0.0.0"; } && bad { address = "::"; };
assert bad { port = "8181"; } && bad { port = 1023; } && bad { port = 65536; };
assert bad { legacyLabel = "bad/label"; } && bad { legacyLabel = "org.nix-community.home.setup-qmd"; };
assert bad { legacyLabel = "example.old-qmd"; } == !mac;
assert lib.all (needle: lib.hasInfix needle invocation) [
  "/example/bin/env -i" "INDEX_PATH=" "QMD_CONFIG_DIR=/example/empty"
  "/example/bin/qmd --index manual-1 mcp --http --host ::1 --port 18181"
];
assert !lib.any (needle: lib.hasInfix needle invocation) [ "--daemon" "update" "embed" " -lc" ];
assert hm == null || (if mac then
  agent.enable && agent.domain == "gui"
  && builtins.length agent.config.ProgramArguments == 1
  && agent.config.KeepAlive.SuccessfulExit == false && agent.config.KeepAlive.Crashed
  && agent.config.RunAtLoad && agent.config.ThrottleInterval == 30
  && agent.config.ProcessType == "Background"
  && lib.hasInfix "example.old-qmd" activation.data
  && builtins.elem "writeBoundary" activation.before
  && !(config.systemd.user.services ? setup-qmd)
else
  service.Service.UMask == "0077" && service.Service.Restart == "on-failure"
  && service.Install.WantedBy == [ "default.target" ]
  && !(config.launchd.agents ? setup-qmd)
  && !(config.home.activation ? checkPreviousQmd));
true
