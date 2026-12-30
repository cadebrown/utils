# Reusable niri session. Import homeManager and systemModule into their
# respective module systems; the caller supplies its own niri configuration.
{ pkgs, theme, extraDisks ? [ ], firefoxVendorExtensions ? false, ... }:
let
  lib = pkgs.lib;
  color = value: lib.removePrefix "#" value;
  disks = lib.imap0 (index: path: {
    name = "disk#extra${toString index}";
    value = { inherit path; format = "{path} {percentage_used}%"; };
  }) extraDisks;
  packages = with pkgs; [
    pavucontrol xwayland-satellite
    noto-fonts noto-fonts-color-emoji nerd-fonts.symbols-only
  ];
  lock = "${lib.getExe pkgs.swaylock} -f";
in
{
  inherit packages;

  homeManager = { ... }: {
    home.packages = packages;
    home.sessionVariables.NIXOS_OZONE_WL = "1";
    gtk = {
      enable = true;
      font = { name = theme.font; size = 11; };
      iconTheme = { name = "Papirus-Dark"; package = pkgs.papirus-icon-theme; };
    };
    home.pointerCursor = {
      enable = true;
      name = "Bibata-Modern-Classic";
      package = pkgs.bibata-cursors;
      size = 24;
      gtk.enable = true;
      x11.enable = true;
    };

    programs.waybar = {
      enable = true;
      systemd.enable = true;
      settings.main = {
        layer = "top";
        position = "top";
        height = 28;
        modules-left = [ "niri/workspaces" "niri/window" ];
        modules-center = [ "clock" ];
        modules-right = [ "cpu" "memory" "disk" ] ++ map (disk: disk.name) disks ++ [ "network" "pulseaudio" "tray" ];
        "niri/window".max-length = 80;
        clock = { format = "{:%a %b %d  %H:%M}"; tooltip-format = "<tt>{calendar}</tt>"; };
        cpu.format = "CPU {usage}%";
        memory.format = "RAM {percentage}%";
        disk = { path = "/"; format = "Disk {percentage_used}%"; };
        network = { format-wifi = "{essid} {signalStrength}%"; format-ethernet = "{ipaddr}"; format-disconnected = "offline"; };
        pulseaudio = { format = "Vol {volume}%"; format-muted = "muted"; on-click = "${pkgs.wireplumber}/bin/wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle"; on-click-right = "${lib.getExe pkgs.pavucontrol}"; };
        tray.spacing = 8;
      } // lib.listToAttrs disks;
      style = ''
        * { font-family: "${theme.font}"; font-size: 11px; }
        window#waybar { background: ${theme.background}; color: ${theme.foreground}; }
        #workspaces button { color: ${theme.muted}; padding: 0 6px; }
        #workspaces button.active { color: ${theme.accent}; }
        #clock, #cpu, #memory, #disk, #network, #pulseaudio, #tray { padding: 0 6px; }
      '';
    };

    programs.fuzzel = {
      enable = true;
      settings = {
        main = { font = "${theme.font}:size=11"; width = 50; lines = 12; };
        key-bindings = { prev = "Up Control+p Control+k"; next = "Down Control+n Control+j"; delete-line-forward = "none"; };
        colors = {
          background = "${color theme.background}ff";
          text = "${color theme.foreground}ff";
          match = "${color theme.cyan}ff";
          selection = "${color theme.border}ff";
          selection-text = "${color theme.foreground}ff";
          selection-match = "${color theme.accent}ff";
          border = "${color theme.accent}ff";
        };
      };
    };
    services.mako = {
      enable = true;
      settings = {
        default-timeout = 5000;
        font = "${theme.font} 11";
        background-color = theme.background;
        text-color = theme.foreground;
        border-color = theme.accent;
      };
    };
    programs.swaylock = {
      enable = true;
      settings = {
        color = color theme.background;
        font = theme.font;
        indicator-caps-lock = true;
        show-failed-attempts = true;
        ring-color = color theme.border;
        ring-ver-color = color theme.cyan;
        ring-wrong-color = color theme.red;
        key-hl-color = color theme.green;
        text-color = color theme.foreground;
      };
    };
    services.swayidle = {
      enable = true;
      timeouts = [
        { timeout = 600; command = lock; }
        { timeout = 900; command = "${lib.getExe pkgs.niri} msg action power-off-monitors"; resumeCommand = "${lib.getExe pkgs.niri} msg action power-on-monitors"; }
      ];
      events.before-sleep = lock;
    };
    services.polkit-gnome.enable = true;

    programs.firefox = {
      enable = true;
      profiles.default.settings = lib.mapAttrs (_: lib.mkDefault) {
        "browser.aboutConfig.showWarning" = false;
        "browser.newtabpage.activity-stream.feeds.section.topstories" = false;
        "browser.newtabpage.activity-stream.showSponsored" = false;
        "browser.newtabpage.activity-stream.showSponsoredTopSites" = false;
        "browser.tabs.closeWindowWithLastTab" = false;
      };
      policies = {
        DisableTelemetry = lib.mkDefault true;
        DisableFirefoxStudies = lib.mkDefault true;
        DisablePocket = lib.mkDefault true;
      } // lib.optionalAttrs firefoxVendorExtensions {
        ExtensionSettings = lib.mapAttrs (_: slug: {
          install_url = "https://addons.mozilla.org/firefox/downloads/latest/${slug}/latest.xpi";
          installation_mode = "force_installed";
        }) {
          "{d7742d87-e61d-4b78-b8a1-b469842139fa}" = "vimium-ff";
          "uBlock0@raymondhill.net" = "ublock-origin";
          "FirefoxColor@mozilla.com" = "firefox-color";
        };
      };
    };
    programs.imv = {
      enable = true;
      settings.options.background = lib.mkDefault (color theme.background);
    };
    programs.zathura = {
      enable = true;
      options = {
        default-bg = lib.mkDefault theme.background;
        default-fg = lib.mkDefault theme.foreground;
      };
    };
    programs.mpv = {
      enable = true;
      bindings = lib.mapAttrs (_: lib.mkDefault) {
        h = "seek -5"; l = "seek 5";
        H = "seek -60"; L = "seek 60";
        j = "add volume -5"; k = "add volume 5";
      };
    };
  };

  systemModule = { config, lib, ... }: {
    programs.niri = { enable = true; useNautilus = false; };
    services.greetd = {
      enable = true;
      useTextGreeter = true;
      settings.default_session.command = "${pkgs.tuigreet}/bin/tuigreet --time --asterisks --cmd ${pkgs.niri}/bin/niri-session";
    };
    services.gnome.gnome-keyring.enable = true;
    security.pam.services.greetd.enableGnomeKeyring = true;
    security.pam.services.swaylock = { };
    xdg.portal = {
      extraPortals = [ pkgs.xdg-desktop-portal-gtk ];
      config.niri = lib.mkForce {
        default = [ "gtk" ];
        "org.freedesktop.impl.portal.ScreenCast" = [ "gnome" ];
        "org.freedesktop.impl.portal.Screenshot" = [ "gnome" ];
        "org.freedesktop.impl.portal.Secret" = [ "gnome-keyring" ];
      };
    };
    environment.sessionVariables.NIXOS_OZONE_WL = "1";
    fonts.packages = [ pkgs.noto-fonts pkgs.noto-fonts-color-emoji pkgs.nerd-fonts.symbols-only ];
    services.pipewire = { enable = true; pulse.enable = true; };
    security.rtkit.enable = true;
    environment.etc = lib.mkIf (lib.elem "nvidia" config.services.xserver.videoDrivers) {
      "nvidia/nvidia-application-profiles-rc.d/50-niri.json".text = builtins.toJSON {
        rules = [{ pattern = { feature = "procname"; matches = "niri"; }; profile = "niri-buffer-pool"; }];
        profiles = [{ name = "niri-buffer-pool"; settings = [{ key = "GLVidHeapReuseRatio"; value = 0; }]; }];
      };
    };
  };
}
