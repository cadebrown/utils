{ pkgs
, rex ? {}
, zellij ? false
, manageTmux ? false
, ssh ? {}
, interactiveShell ? null
, ghosttyTerminfo ? false
, ...
}:
let
  inherit (pkgs) lib;
  terminal = import ./rex (rex // { inherit pkgs; });
  alternative = if zellij then import ./mux/zellij.nix { inherit pkgs; shellName = if interactiveShell == null then "zsh" else interactiveShell; }
    else { packages = []; files = {}; };
  client = import ./ssh (ssh // { inherit pkgs; });
  shell = import ../shell/interpreter.nix { inherit pkgs; name = interactiveShell; };
  settings = builtins.readFile ./tmux.conf + lib.optionalString (interactiveShell != null) ''
    set -g default-shell "${shell.path}"
  '';
in {
  packages = [
    pkgs.tmux
    pkgs.mosh
    (pkgs.writeShellApplication {
      name = "ssh-resume";
      runtimeInputs = [ pkgs.openssh pkgs.mosh ];
      text = builtins.readFile ./ssh-resume;
    })
  ] ++ terminal.packages ++ alternative.packages
    ++ lib.optional (interactiveShell != null) shell.package
    ++ lib.optional (ghosttyTerminfo && pkgs.stdenv.hostPlatform.isLinux) pkgs.ghostty.terminfo;
  files = {
    ".config/ssh-resume/ssh.conf" = builtins.readFile ./ssh.conf;
    ".config/ssh-resume/tmux.conf" = settings;
  } // lib.optionalAttrs manageTmux {
    ".config/tmux/tmux.conf" = "source-file ~/.config/ssh-resume/tmux.conf\n";
  } // client.files // terminal.files // alternative.files;
  rexPackage = if terminal.packages == [] then null else builtins.head terminal.packages;
  inherit (terminal) homeManager;
}
