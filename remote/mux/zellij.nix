# Import explicitly in a profile; it does not modify the live configuration.
{ pkgs, shellName ? "zsh" }:
let shell = import ../../shell/interpreter.nix { inherit pkgs; name = shellName; };
in {
  packages = [ pkgs.zellij shell.package ];
  files.".config/zellij/config.kdl" = ''
    default_shell "${shell.path}"
    scroll_buffer_size 50000
    copy_on_select false
    default_mode "locked"
    session_serialization false
    show_setup_screen false
    show_startup_tips false
    show_release_notes false
  '';
}
