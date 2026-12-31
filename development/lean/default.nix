# Expose the compiler tree under share/, away from Elan's PATH proxies.
# A profile switch updates the stable symlink registered by the user.
{
  pkgs,
  compiler ? if pkgs.stdenv.hostPlatform.system == "aarch64-darwin"
    then import ./darwin.nix { inherit pkgs; }
    else pkgs.lean4,
}:
let
  launcher = pkgs.writeShellApplication {
    name = "lean-workstation";
    runtimeInputs = [ pkgs.elan pkgs.coreutils pkgs.diffutils pkgs.yq-go ];
    text = ''
      compiler=${compiler}
      version=${pkgs.lib.escapeShellArg compiler.version}
    '' + builtins.readFile ./enroll.sh;
  };
in
pkgs.runCommand "lean-workstation-${compiler.version}" {
  pname = "lean-workstation";
  inherit (compiler) version;
  passthru.workstationReference = compiler;
  meta = {
    mainProgram = "lean-workstation";
    homepage = "https://lean-lang.org/";
    description = "Register the workstation's Lean compiler with Elan on demand";
  };
} ''
  export HOME="$TMPDIR/home" ELAN_HOME="$TMPDIR/home/.elan"
  mkdir -p "$ELAN_HOME/toolchains" "$out/bin" "$out/share/lean-workstation"
  # Recognize the exact empty file produced by this Elan version. Never
  # normalize a user's settings to discover whether they were customized.
  ${pkgs.elan}/bin/elan dump-state --no-net >/dev/null
  cp "$ELAN_HOME/settings.toml" "$out/share/lean-workstation/empty.toml"
  ln -s ${compiler} "$out/share/lean-workstation/toolchain"
  ln -s ${launcher}/bin/lean-workstation "$out/bin/lean-workstation"
''
