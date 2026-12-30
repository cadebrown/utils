# Linux niri session

`default.nix` takes a Linux `pkgs`, a `theme` and optional `extraDisks` (mount paths) and `firefoxVendorExtensions` (default `false`), and returns `homeManager`, `systemModule` and `packages`. Import the first into Home Manager and the second into NixOS. Theme font and mono are font family names; background, foreground, muted, accent, cyan, red, green and border are `#rrggbb` strings. Install the fonts named by the theme separately. Firefox, imv, zathura and mpv are configured through Home Manager; the modules do not set default applications or create associations. Firefox policy disables telemetry, studies and Pocket. Opting into `firefoxVendorExtensions` enables forced installation of Vimium FF, uBlock Origin and Firefox Color from Mozilla Add-ons; this requires network access by Firefox and lets the vendor update those add-ons. Firefox Color is installed without a managed color palette. Preferences and viewer settings can be overridden through the corresponding Home Manager options.

The caller supplies the niri configuration and starts the session with `niri-session`. Its graphical session target starts the bar, idle manager and authentication agent. Mako is D-Bus activated. Do not launch another instance of these programs in niri startup. The NixOS module provides the login, audio, portal and PAM configuration; standalone Home Manager needs equivalent host services. NVIDIA systems receive a niri buffer-pool profile only when the NixOS NVIDIA driver is selected.

Evaluate both module systems against local source trees, without activating them:

```sh
nix eval --impure --json --expr 'import ./desktop/linux/test.nix {
  nixpkgs = /path/to/nixpkgs; homeManager = /path/to/home-manager;
}'
```

Evaluation does not exercise a graphical login, hardware, screen sharing, notification delivery or suspend/resume; test those in a disposable Linux session before adoption.
