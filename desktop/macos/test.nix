# A pure evaluation. No application, machine preference, or external input is needed.
let
  profile = options: import ./default.nix ({
    pkgs = { fish = "/example/fish"; ghostty-bin = "ghostty"; ubuntu-classic = "fonts"; };
  } // options);
  defaults = profile {};
  disabled = profile { ghostty = false; finderFavorites = []; };
  custom = profile {
    linearMouse = true;
    finderFavorites = [ "/Applications" "~/Project Files" ];
    screenshotDirectory = "~/Pictures/Captures";
  };
  template = ".config/setup/templates";
  terminal = builtins.split "\n" defaults.files.".config/ghostty/config.ghostty";
  mouse = builtins.fromJSON custom.files."${template}/linearmouse.json";
  faster = profile { linearMouse = true; mouseWheelPixels = 48; };
  fastMouse = builtins.fromJSON faster.files."${template}/linearmouse.json";
  invalid = options: !(builtins.tryEval (profile options)).success;
in
assert builtins.elem "command = /example/fish/bin/fish -l"
  (builtins.split "\n" (profile { interactiveShell = "fish"; }).files.".config/ghostty/config.ghostty");
assert defaults.packages == [ "ghostty" "fonts" ];
assert defaults.darwinDefaults == {};
assert builtins.attrNames defaults.files == [
  ".config/ghostty/config.ghostty" "${template}/finder-favorites.txt"
];
assert builtins.elem "font-family = Ubuntu Mono" terminal;
assert builtins.elem "macos-option-as-alt = left" terminal;
assert builtins.elem "copy-on-select = none" terminal;
assert defaults.files."${template}/finder-favorites.txt" == "~/Downloads\n~/Documents\n/Applications\n";
assert disabled == { packages = []; files = {}; darwinDefaults = {}; };
assert custom.files."${template}/finder-favorites.txt" == "/Applications\n~/Project Files\n";
assert custom.darwinDefaults == {
  NSGlobalDomain."com.apple.swipescrolldirection" = true;
  screencapture = { location = "~/Pictures/Captures"; target = "file"; };
};
assert mouse.schemes == [{
  "if".device.category = "mouse";
  pointer.disableAcceleration = true;
  scrolling = { distance = { vertical = "24px"; horizontal = "24px"; }; reverse.vertical = true; };
}];
assert (builtins.head fastMouse.schemes).scrolling.distance == { vertical = "48px"; horizontal = "24px"; };
assert invalid { mouseWheelPixels = 0; };
assert invalid { mouseWheelPixels = "48"; };
assert (profile { linearMouse = true; }).darwinDefaults == {
  NSGlobalDomain."com.apple.swipescrolldirection" = true;
};
assert (profile { screenshotDirectory = "/Volumes/Archive"; }).darwinDefaults == {
  screencapture = { location = "/Volumes/Archive"; target = "file"; };
};
assert invalid { finderFavorites = [ "~/Documents\n/Applications" ]; };
assert invalid { finderFavorites = [ 123 ]; };
assert invalid { screenshotDirectory = "relative"; };
assert invalid { screenshotDirectory = "~/../Elsewhere"; };
true
