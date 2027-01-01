# nix eval --impure --json --expr 'import ./test.nix { nixpkgs = /path/to/nixpkgs; homeManager = /path/to/home-manager; }'
{ nixpkgs, homeManager }:
let
  pkgs = import nixpkgs { system = "x86_64-linux"; };
  theme = {
    font = "Sans"; mono = "Monospace";
    background = "#101010"; foreground = "#eeeeee"; muted = "#999999";
    accent = "#6699ff"; cyan = "#66ffff"; red = "#ff6666";
    green = "#66ff66"; border = "#333333";
  };
  session = import ./default.nix { inherit pkgs theme; extraDisks = [ "/data" ]; };
  home = import (homeManager + "/modules") {
    inherit pkgs;
    configuration = {
      imports = [ session.homeManager ];
      home = { username = "example"; homeDirectory = "/home/example"; stateVersion = "26.05"; };
    };
  };
  vendorSession = import ./default.nix { inherit pkgs theme; firefoxVendorExtensions = true; };
  enabled = import ./default.nix { inherit pkgs theme; codeDefaults = true; steam = true; };
  vendorHome = import (homeManager + "/modules") {
    inherit pkgs;
    configuration = {
      imports = [ vendorSession.homeManager ];
      home = { username = "example"; homeDirectory = "/home/example"; stateVersion = "26.05"; };
    };
  };
  system = (import (nixpkgs + "/nixos/lib/eval-config.nix") {
    system = "x86_64-linux";
    modules = [ session.systemModule {
      system.stateVersion = "24.11";
      fileSystems."/" = { device = "/dev/example"; fsType = "ext4"; };
      boot.loader.grub.devices = [ "/dev/example" ];
    } ];
  }).config;
  nvidiaSystem = (import (nixpkgs + "/nixos/lib/eval-config.nix") {
    system = "x86_64-linux";
    modules = [ enabled.systemModule {
      system.stateVersion = "24.11";
      services.xserver.videoDrivers = [ "nvidia" ];
      xdg.mime.defaultApplications."text/x-rst" = "other.desktop";
    } ];
  }).config;
  bar = home.config.programs.waybar.settings.main;
  vendor = vendorHome.config.programs.firefox.policies.ExtensionSettings;
  types = nvidiaSystem.xdg.mime.defaultApplications;
  profile = "nvidia/nvidia-application-profiles-rc.d/50-niri.json";
  checkAssertions = assertions: builtins.filter (item: !item.assertion) assertions == [ ];
in
assert checkAssertions home.config.assertions;
assert checkAssertions system.assertions;
assert home.config.programs.waybar.settings.main."disk#extra0".path == "/data";
assert bar.height == 28 && bar.disk.path == "/";
assert bar.memory.interval == 2 && pkgs.lib.hasInfix "{used:0.1f}" bar.memory.tooltip-format;
assert pkgs.lib.hasInfix "{avg_frequency}" bar.cpu.tooltip-format;
assert builtins.all (disk: disk.unit == "TB"
  && pkgs.lib.hasInfix "{specific_used:0.2f}" disk.tooltip-format)
  [ bar.disk bar."disk#extra0" ];
assert builtins.all (arg: pkgs.lib.hasInfix arg bar.network.tooltip-format)
  [ "{bandwidthDownBytes}" "{bandwidthUpBytes}" "{ifname}" "{cidr}" ];
assert map (x: x.timeout) home.config.services.swayidle.timeouts == [ 600 900 ];
assert home.config.services.swayidle.events.before-sleep != null;
assert (builtins.elemAt home.config.services.swayidle.timeouts 1).resumeCommand != null;
assert home.config.programs.fuzzel.settings.key-bindings.delete-line-forward == "none";
assert pkgs.lib.hasSuffix "/bin/foot" home.config.programs.fuzzel.settings.main.terminal;
assert home.config.gtk.iconTheme.name == "Papirus-Dark";
assert home.config.programs.mpv.bindings.k == "add volume 5";
assert home.config.programs.imv.settings.options.background == "101010";
assert home.config.programs.zathura.options.default-bg == "#101010";
assert home.config.programs.firefox.profiles.default.settings."browser.tabs.closeWindowWithLastTab" == false;
assert home.config.programs.firefox.policies.DisableAppUpdate;
assert !(home.config.programs.firefox.policies ? ExtensionSettings);
assert builtins.length (builtins.attrNames vendor) == 3;
assert vendor ? "uBlock0@raymondhill.net" && vendor ? "FirefoxColor@mozilla.com";
assert builtins.all (pin: pin.installation_mode == "force_installed" && pin.updates_disabled
  && pkgs.lib.hasPrefix "file:///nix/store/" pin.install_url
  && pkgs.lib.hasSuffix ".xpi" pin.install_url) (builtins.attrValues vendor);
assert !system.programs.steam.enable && nvidiaSystem.programs.steam.enable;
assert !nvidiaSystem.programs.steam.remotePlay.openFirewall;
assert !nvidiaSystem.programs.steam.dedicatedServer.openFirewall;
assert !nvidiaSystem.programs.steam.localNetworkGameTransfers.openFirewall;
assert !(system.xdg.mime.defaultApplications ? "text/x-workstation-ts");
assert builtins.all (mime: types.${mime} == "code.desktop"
  && nvidiaSystem.xdg.mime.addedAssociations.${mime} == "code.desktop")
  [ "text/x-workstation-ts" "text/x-workstation-mlir" "text/x-python"
    "application/json" "text/markdown" "application/yaml" "text/csv" "text/x-c++src" ];
assert types."text/x-rst" == "other.desktop";
assert builtins.all (mime: (types.${mime} or "") != "code.desktop")
  [ "application/octet-stream" "application/x-executable" "application/zip"
    "inode/directory" "text/html" "x-scheme-handler/https" "video/mp2t" ];
assert home.config.services.polkit-gnome.enable;
assert !(home.config.systemd.user.services ? polkit-agent);
assert system.xdg.portal.config.niri.default == "gtk";
assert system.xdg.portal.config.niri."org.freedesktop.impl.portal.ScreenCast" == "gnome";
assert system.services.greetd.enable && system.services.greetd.useTextGreeter;
assert builtins.any (p: pkgs.lib.getName p == "gnome-keyring" && builtins.any
  (patch: pkgs.lib.hasSuffix "gnome-keyring-unlock-queue.patch" (toString patch)) (p.patches or [ ]))
  system.services.dbus.packages;
assert !(builtins.hasAttr profile system.environment.etc);
assert builtins.hasAttr profile nvidiaSystem.environment.etc;
{
  home = home.activationPackage.drvPath;
  vendorHome = vendorHome.activationPackage.drvPath;
  nixos = system.system.build.toplevel.drvPath;
}
