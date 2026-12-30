{ pkgs, shell, theme }:
let
  color = pkgs.lib.removePrefix "#";
in
{
  # The compositor owns F12. Run one resident instance, with no login window.
  ghostty = ''
    font-family = ${theme.mono}
    font-size = 14
    background = ${theme.background}
    foreground = ${theme.foreground}
    cursor-color = ${theme.accent}
    background-opacity = ${builtins.toJSON theme.opacity}
    quick-terminal-position = top
    quick-terminal-size = 100%,100%
    quick-terminal-screen = mouse
    quick-terminal-animation-duration = 0
    quick-terminal-autohide = false
    gtk-single-instance = true
    quit-after-last-window-closed = false
    copy-on-select = none
    clipboard-read = ask
    command = ${shell.path} -l
    shell-integration = ${shell.integration}
  '';
  foot = ''
    [main]
    shell=${shell.path} -l
    font=${theme.mono}:size=14,Symbols Nerd Font Mono:size=14
    pad=8x8 center
    selection-target=none

    [mouse]
    hide-when-typing=yes

    [scrollback]
    lines=50000

    [colors-dark]
    foreground=${color theme.foreground}
    background=${color theme.background}
    regular0=${color theme.border}
    regular1=${color theme.red}
    regular2=${color theme.green}
    regular3=${color theme.yellow}
    regular4=${color theme.accent}
    regular5=${color theme.purple}
    regular6=${color theme.cyan}
    regular7=${color theme.foreground}
  '';
  # Rex's Lua settings API currently configures resume rules. Appearance and
  # global shortcuts have a separate native UI. Keep this as a review sheet.
  rex = ''
    Settings → Interface → Quick Terminal
    Shortcut    Leave blank. Hammerspoon sends F12 to client.quick_terminal.toggle.
    Host        This Mac
    Close when focus is lost    Off

    Quick Terminal Window
    Open on     Active window
    Pin to      Top
    Width       100%
    Height      100%
    Style       Custom
    Transparency    ${toString (builtins.floor (100.5 - 100 * theme.opacity))}%
    Font        ${theme.mono} 14
    Palette     ${theme.background} on the background, ${theme.foreground} for text, ${theme.accent} for focus
    Prefer silent, local activity badges. Avoid duplicate agent alerts.
    Keep Ghostty independent on Right Option+Shift+Return.
  '';
}
