# The service talks only to an isolated virtual X server, inside a Nix build.
# This exercises the packaged CopyQ API. niri's native Wayland path is a
# separate graphical-session check.
{ pkgs }:
let
  worker = import ./default.nix { inherit pkgs; maxItems = 3; hours = 2; };
in pkgs.runCommand "clipboard-fixture" {
  nativeBuildInputs = worker.packages ++ [ pkgs.xvfb-run pkgs.dbus pkgs.xclip ];
} ''
  export HOME="$TMPDIR/home" XDG_RUNTIME_DIR="$TMPDIR/runtime" QT_QPA_PLATFORM=xcb
  mkdir -m700 -p "$HOME" "$XDG_RUNTIME_DIR"
  unset WAYLAND_DISPLAY
  export SETUP_VIRTUAL_DISPLAY=1
  xvfb-run -a dbus-run-session -- bash ${./test-headless.sh}
  touch "$out"
''
