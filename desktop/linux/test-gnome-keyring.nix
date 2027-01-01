# Unlock a throwaway keyring from several clients on a private bus.
{ pkgs }:
let
  python = pkgs.python3.withPackages (p: [ p.jeepney ]);
  fixed = (import ./gnome-keyring.nix pkgs pkgs).gnome-keyring;
in
pkgs.runCommand "gnome-keyring-parallel-unlock" { nativeBuildInputs = [ python pkgs.dbus ]; } ''
  python3 ${./test-gnome-keyring.py} ${fixed}
  # Once the packaged daemon passes, the patch is no longer needed.
  if python3 ${./test-gnome-keyring.py} ${pkgs.gnome-keyring} >/dev/null 2>&1; then
    echo "The packaged daemon handles parallel requests. Remove gnome-keyring-unlock-queue.patch." >&2
    exit 1
  fi
  touch "$out"
''
