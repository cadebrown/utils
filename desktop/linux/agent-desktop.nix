# The package installs a command only. A desktop exists only after an explicit start.
{ pkgs }:
assert pkgs.stdenv.hostPlatform.isLinux;
pkgs.runCommandCC "agent-desktop-1.0.0" {
  nativeBuildInputs = [ pkgs.rustc ];
  NIRI = pkgs.lib.getExe pkgs.niri;
  WESTON = "${pkgs.weston}/bin/weston";
  WAYVNC = "${pkgs.wayvnc}/bin/wayvnc";
  MESA = "${pkgs.mesa}";
  SYSTEMD = "${pkgs.systemd}/bin";
  meta.mainProgram = "agent-desktop";
} ''
  mkdir -p "$out/bin" "$out/share/doc/agent-desktop"
  rustc --edition=2021 --crate-name agent_desktop --test ${./agent-desktop.rs} -o tests
  ./tests
  rustc --edition=2021 --crate-name agent_desktop -C opt-level=2 ${./agent-desktop.rs} -o "$out/bin/agent-desktop"
  install -m 0444 ${./agent-desktop.md} "$out/share/doc/agent-desktop/README.md"
''
