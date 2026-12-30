# Keep the complete upstream permission checks. If access is denied, stop
# instead of resetting a privacy category for every application on the Mac.
{ lib, ... }:
let
  warn = service:
    ''printf >&2 'Permission denied for %s. Retrying the original check without resetting any permissions.\n' ${lib.escapeShellArg service}'';
  services = [ "SystemPolicySysAdminFiles" "SystemPolicyAppBundles" ];
in {
  options.system.checks.text = lib.mkOption {
    apply = script:
      let guarded = lib.replaceStrings
        (map (name: "tccutil reset ${name} > /dev/null") services)
        (map warn services)
        script;
      in assert lib.assertMsg (!(lib.hasInfix "tccutil reset" guarded))
        "Review the upstream macOS permission retry before enabling it";
        guarded;
  };
}
