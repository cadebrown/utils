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
        ProgramArguments = [ "/usr/bin/open" "-g" "-j" "${dir}/${name}" ];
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
      target=${lib.escapeShellArg dir}
      source=${lib.escapeShellArg "${applications}/Applications"}
      for name in ${lib.escapeShellArgs checked}; do
        if [ ! -d "$source/$name" ]; then
          printf >&2 'Selected login application %s is absent from home.packages; activation stopped.\n' "$name"
          exit 1
        fi
      done
      if [ -L "$target" ]; then
        printf >&2 'Cannot safely update a symlinked application directory %s. Resolve the linkApps migration before switching.\n' "$target"
        exit 1
      fi
      if [ -d "$target" ]; then
        if ! processes="$(/bin/ps -axo command=)"; then
          printf >&2 'Cannot inspect running applications; activation stopped.\n'
          exit 1
        fi
        while IFS= read -r command; do
          for bundle in "$target"/*.app; do
            [ -d "$bundle" ] || continue
            case "$command" in
              "$bundle"/Contents/*)
                candidate="$source/''${bundle##*/}"
                if [ ! -d "$candidate" ]; then
                  printf >&2 'Cannot update running application %s: it would be removed. Quit it and retry.\n' "$bundle"
                  exit 1
                fi
                if ! changes="$(${lib.getExe pkgs.rsync} --recursive --checksum --perms --links --copy-unsafe-links --specials --delete --chmod=+w --dry-run --itemize-changes "$candidate/" "$bundle/")"; then
                  printf >&2 'Cannot compare running application %s; activation stopped.\n' "$bundle"
                  exit 1
                fi
                if [ -n "$changes" ]; then
                  printf >&2 'Cannot update running application %s. Quit it and retry.\n' "$bundle"
                  exit 1
                fi
                ;;
            esac
          done
        done <<< "$processes"
      fi
    ''
  );
}
