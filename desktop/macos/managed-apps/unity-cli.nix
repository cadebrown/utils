# Hub owns the binary. Reject an unreviewed replacement before execution.
{ pkgs, hub }:
assert builtins.match "[A-Za-z0-9.-]+" hub.cliId != null;
assert builtins.match "[0-9a-f]{64}" hub.cliHash != null;
pkgs.writeShellApplication {
  name = "unity";
  text = ''
    exe="/Applications/Unity Hub.app/Contents/Resources/unity"
    if [[ ! -x $exe || -L $exe ]]; then
      echo 'Review the selected Unity Hub install with workstation-mac-apps check unity-hub.' >&2
      exit 1
    fi
    digest=$(/usr/bin/shasum -a 256 < "$exe")
    if [[ ''${digest%% *} != "${hub.cliHash}" ]]; then
      echo 'Unity CLI differs from the selected Hub release. Review the new build before running it.' >&2
      exit 1
    fi
    /usr/bin/codesign --verify --strict \
      -R='anchor apple generic and identifier "${hub.cliId}" and certificate leaf[subject.OU] = "${hub.team}"' "$exe"
    exec "$exe" "$@"
  '';
  meta = {
    description = "Verified command from the system Unity Hub install";
    homepage = "https://docs.unity.com/en-us/unity-cli";
    platforms = [ "aarch64-darwin" ];
  };
}
