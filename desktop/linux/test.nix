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
    modules = [ session.systemModule {
      system.stateVersion = "24.11";
      services.xserver.videoDrivers = [ "nvidia" ];
    } ];
  }).config;
  profile = "nvidia/nvidia-application-profiles-rc.d/50-niri.json";
  checkAssertions = assertions: builtins.filter (item: !item.assertion) assertions == [ ];
in
assert checkAssertions home.config.assertions;
assert checkAssertions system.assertions;
assert home.config.programs.waybar.settings.main."disk#extra0".path == "/data";
assert home.config.services.swayidle.events.before-sleep != null;
assert (builtins.elemAt home.config.services.swayidle.timeouts 1).resumeCommand != null;
assert home.config.programs.fuzzel.settings.key-bindings.delete-line-forward == "none";
assert home.config.gtk.iconTheme.name == "Papirus-Dark";
assert home.config.programs.mpv.bindings.k == "add volume 5";
assert home.config.programs.imv.settings.options.background == "101010";
assert home.config.programs.zathura.options.default-bg == "#101010";
assert home.config.programs.firefox.profiles.default.settings."browser.tabs.closeWindowWithLastTab" == false;
assert !(home.config.programs.firefox.policies ? ExtensionSettings);
assert vendorHome.config.programs.firefox.policies.ExtensionSettings."uBlock0@raymondhill.net".installation_mode == "force_installed";
assert home.config.services.polkit-gnome.enable;
assert !(home.config.systemd.user.services ? polkit-agent);
assert system.xdg.portal.config.niri.default == "gtk";
assert system.xdg.portal.config.niri."org.freedesktop.impl.portal.ScreenCast" == "gnome";
assert system.services.greetd.enable && system.services.greetd.useTextGreeter;
assert !(builtins.hasAttr profile system.environment.etc);
assert builtins.hasAttr profile nvidiaSystem.environment.etc;
{
  home = home.activationPackage.drvPath;
  nixos = system.system.build.toplevel.drvPath;
}
