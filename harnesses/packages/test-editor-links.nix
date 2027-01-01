# Build the selected applications and inspect the command names without
# launching a profile. Exercise the unqualified agent alias with a second owner.
{ pkgs }:
let
  inherit (pkgs) lib;
  packageNames = [ "code-cursor" "grok-build" "antigravity-cli" ];
  selection = import ../. { inherit pkgs packageNames; };
  clients = lib.take (builtins.length packageNames) selection.packages;
  joined = paths: pkgs.buildEnv {
    name = "editor-command-check";
    inherit paths;
    pathsToLink = [ "/bin" ];
    ignoreCollisions = false;
  };
  commands = joined clients;
  alternative = pkgs.writeShellScriptBin "agent" "exit 0";
  withOtherOwner = joined (clients ++ [ alternative ]);
in pkgs.runCommand "check-editor-command-owners" {} ''
  ${lib.concatMapStringsSep "\n" (pkg: ''
    test -x "${commands}/bin/${pkg.meta.mainProgram}"
    test "${commands}/bin/${pkg.meta.mainProgram}" -ef "${lib.getExe pkg}"
    test "${withOtherOwner}/bin/${pkg.meta.mainProgram}" -ef "${lib.getExe pkg}"
  '') clients}
  test ! -e "${commands}/bin/cursor-agent"
  test "${commands}/bin/agent" -ef "${commands}/bin/grok"
  test "${withOtherOwner}/bin/agent" -ef "${alternative}/bin/agent"
  test "${commands}/bin/grok-build" -ef "${commands}/bin/cursor"
  test ! "${commands}/bin/grok-build" -ef "${commands}/bin/grok"
  ${lib.optionalString pkgs.stdenv.hostPlatform.isDarwin ''
    test "${commands}/bin/grok-build" -ef "${builtins.head clients}/Applications/Grok Build.app/Contents/Resources/app/bin/grok-build"
    test ! -e "${builtins.head clients}/Applications/Cursor.app"
  ''}
  ${lib.optionalString pkgs.stdenv.hostPlatform.isLinux ''
    grep -Fx 'Name=Grok Build' "${builtins.head clients}/share/applications/cursor.desktop"
    grep -Fx 'Exec=grok-build %F' "${builtins.head clients}/share/applications/cursor.desktop"
  ''}
  touch "$out"
''
