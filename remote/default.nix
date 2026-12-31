{ pkgs
, rex ? {}
, zellij ? false
, manageTmux ? false
, tmuxEntry ? "xdg"
, paneKeys ? false
, allowApplicationClipboard ? false
, scrollbackLines ? 50000
, ssh ? {}
, interactiveShell ? null
, ghosttyTerminfo ? false
, ...
}:
let
  inherit (pkgs) lib;
  terminal = import ./rex (rex // { inherit pkgs; });
  alternative = if zellij then import ./mux/zellij.nix { inherit pkgs scrollbackLines; shellName = if interactiveShell == null then "zsh" else interactiveShell; }
    else { packages = []; files = {}; };
  client = import ./ssh (ssh // { inherit pkgs; });
  shell = import ../shell/interpreter.nix { inherit pkgs; name = interactiveShell; };
  entry = if tmuxEntry == "home" then ".tmux.conf" else ".config/tmux/tmux.conf";
  settings = builtins.replaceStrings
    [ "history-limit 50000" ] [ "history-limit ${toString scrollbackLines}" ]
    (builtins.readFile ./tmux.conf)
    + lib.optionalString allowApplicationClipboard "set -s set-clipboard on\n"
    + lib.optionalString (interactiveShell != null) ''
      set -g default-shell "${shell.path}"
    ''
    + lib.optionalString paneKeys (builtins.readFile ./mux/panes.conf);
  useKeychain = ssh.macKeychain or false;
in
assert builtins.isBool manageTmux && builtins.isBool paneKeys && builtins.isBool allowApplicationClipboard;
assert builtins.isInt scrollbackLines && scrollbackLines > 0 && scrollbackLines <= 1000000;
assert builtins.elem tmuxEntry [ "home" "xdg" ];
{
  packages = [
    pkgs.tmux
    pkgs.mosh
    (pkgs.writeShellApplication {
      name = "ssh-resume";
      runtimeInputs = [ pkgs.mosh ] ++ lib.optional (!useKeychain) pkgs.openssh;
      # Apple's SSH client implements UseKeychain, including Mosh's bootstrap.
      text = lib.optionalString useKeychain ''
        PATH="/usr/bin:$PATH"
      '' + builtins.readFile ./ssh-resume;
    })
  ] ++ terminal.packages ++ alternative.packages
    ++ lib.optional (interactiveShell != null) shell.package
    ++ lib.optional (ghosttyTerminfo && pkgs.stdenv.hostPlatform.isLinux) pkgs.ghostty.terminfo;
  files = {
    ".config/ssh-resume/ssh.conf" = builtins.readFile ./ssh.conf;
    ".config/ssh-resume/tmux.conf" = settings;
  } // lib.optionalAttrs manageTmux {
    ${entry} = "source-file ~/.config/ssh-resume/tmux.conf\n";
  } // client.files // terminal.files // alternative.files;
  rexPackage = if terminal.packages == [] then null else builtins.head terminal.packages;
  inherit (terminal) homeManager;
}
