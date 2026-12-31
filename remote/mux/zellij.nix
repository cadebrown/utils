# Import explicitly in a profile; it does not modify the live configuration.
{ pkgs, shellName ? "zsh", scrollbackLines ? 50000 }:
let shell = import ../../shell/interpreter.nix { inherit pkgs; name = shellName; };
in assert builtins.isInt scrollbackLines && scrollbackLines > 0 && scrollbackLines <= 1000000;
{
  packages = [ pkgs.zellij shell.package ];
  files.".config/zellij/config.kdl" = ''
    default_shell "${shell.path}"
    scroll_buffer_size ${toString scrollbackLines}
    copy_on_select false
    default_mode "locked"
    session_serialization false
    show_setup_screen false
    show_startup_tips false
    show_release_notes false
  '';
}
