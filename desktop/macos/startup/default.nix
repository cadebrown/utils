# Explicit bundle names in Home Manager's copied application directory.
{ pkgs, apps ? [ ] }:
let
  inherit (pkgs) lib;
  valid = name: builtins.isString name && builtins.match "[A-Za-z0-9][A-Za-z0-9 ._+-]*[.]app" name != null;
  checked =
    if !builtins.isList apps || !(builtins.all valid apps) then
      throw "startup apps must be a list of simple .app bundle names"
    else if builtins.length apps != builtins.length (lib.unique apps) then
      throw "startup apps must not contain duplicates"
    else apps;
in
{ config, lib, ... }:
let
  dir = "${config.home.homeDirectory}/${config.targets.darwin.copyApps.directory}";
  applications = pkgs.buildEnv {
    name = "home-manager-applications";
    paths = config.home.packages;
    pathsToLink = [ "/Applications" ];
  };
in
{
  assertions = lib.optional (checked != [ ]) {
    assertion = config.targets.darwin.copyApps.enable && !(lib.hasPrefix "/" config.targets.darwin.copyApps.directory);
    message = "startup agents require copyApps and a home-relative copyApps.directory";
  };

  launchd.agents = lib.listToAttrs (map (name: {
    name = "startup-${lib.removeSuffix ".app" name}";
    value = {
      enable = true;
      domain = "gui";
      config = {
        # Hiding OmniWM hides its workspace panels but leaves their space reserved.
        ProgramArguments = [ "/usr/bin/open" "-g" ]
          ++ lib.optional (name != "OmniWM.app") "-j" ++ [ "${dir}/${name}" ];
        RunAtLoad = true;
        KeepAlive = false;
        LimitLoadToSessionType = "Aqua";
      };
    };
  }) checked);

  # Check every copied bundle, not just selected login items: copyApps replaces
  # the entire directory. Check before any Home Manager activation writes.
  home.activation.guardRunningCopiedApps = lib.mkIf config.targets.darwin.copyApps.enable (
    lib.hm.dag.entryBefore [ "writeBoundary" "copyApps" ] ''
      ${pkgs.runtimeShell} ${./guard.sh} \
        ${lib.escapeShellArg dir} ${lib.escapeShellArg "${applications}/Applications"} \
        /bin/ps ${lib.getExe pkgs.rsync} ${lib.escapeShellArgs checked} || exit 1
    ''
  );
}
