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
    cursor-style = bar
    cursor-style-blink = false
    mouse-hide-while-typing = true
    bell-features = no-system,no-audio,no-attention,no-title,no-border
    scrollback-limit-bytes = 50000000
    scrollback-limit-lines = 50000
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
    shell-integration-features = no-cursor,title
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
    Settings → Interface
    Toolbar layout    Left (vertical tabs)
    Toolbar behavior    Always show
    Preserve width when resizing sidebar    On
    Pane style    Compact
    Pane header behavior    Always show
    Inactive content opacity    100%
    Active pane highlight    On, animation off

    Settings → Interface → Quick Terminal
    Shortcut    F12 in Rex. Release any other F12 bindings first.
    Host        This Mac
    Close when focus is lost    On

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
