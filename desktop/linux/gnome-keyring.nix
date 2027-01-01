# Three programs asking to unlock the keyring together jam the daemon until it
# restarts. Every later gh, git or browser lookup then waits for its timeout.
_: prev: {
  gnome-keyring = prev.gnome-keyring.overrideAttrs (old: {
    patches = (old.patches or [ ]) ++ [ ./gnome-keyring-unlock-queue.patch ];
  });
}
