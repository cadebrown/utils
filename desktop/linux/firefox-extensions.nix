# Pin the actual Mozilla Add-ons archives. Firefox retains signature verification.
{ pkgs }:
let
  pins = {
    "{d7742d87-e61d-4b78-b8a1-b469842139fa}" = {
      url = "https://addons.mozilla.org/firefox/downloads/file/4717567/vimium_ff-2.4.2.xpi";
      hash = "sha256-Ex4qZ1gOeukSWrGXgRWeYUCfrEe0Qfwngqq3Y5bq0ZY=";
    };
    "uBlock0@raymondhill.net" = {
      url = "https://addons.mozilla.org/firefox/downloads/file/5456990/ublock_origin-1.78.2.xpi";
      hash = "sha256-jiq3pTJQs1QzGP5b+YxQFzMylrXSTWBwrdZxQoGNEP4=";
    };
    "FirefoxColor@mozilla.com" = {
      url = "https://addons.mozilla.org/firefox/downloads/file/3643624/firefox_color-2.1.7.xpi";
      hash = "sha256-t/sHtniPcjPdYiPngOGJtMe5VsJcQEk8KNcCBJMkkpI=";
    };
  };
in
builtins.mapAttrs (_: pin: {
  install_url = "file://${pkgs.fetchurl pin}";
  installation_mode = "force_installed";
  updates_disabled = true;
}) pins
