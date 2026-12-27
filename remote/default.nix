{ pkgs, ... }:
{
  packages = [
    pkgs.tmux
    pkgs.mosh
    (pkgs.writeShellApplication {
      name = "ssh-resume";
      runtimeInputs = [ pkgs.openssh pkgs.mosh ];
      text = builtins.readFile ./ssh-resume;
    })
  ];
  files = {
    ".config/ssh-resume/ssh.conf" = builtins.readFile ./ssh.conf;
    ".config/ssh-resume/tmux.conf" = builtins.readFile ./tmux.conf;
  };
}
