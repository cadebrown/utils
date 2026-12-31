{ pkgs, acceleration ? "cpu", ... }:
let
  inherit (pkgs) lib;
  host = pkgs.stdenv.hostPlatform;
  slides = import ./studio/slides.nix { inherit pkgs; };
in {
  description = "Draw diagrams, render math animations, capture video and review media.";
  workflow = "Draw with D2 or Pikchr, optimize a copy with svgo and inspect it with rsvg-convert. Preview a scene with manim -ql scene.py Demo or render a presentation with manim-slides render slides.py Talk. Record a short sample in OBS, edit a copy in Kdenlive and compare playback in mpv and VLC.";
  packages = with pkgs; [
    d2 pikchr svgo scour librsvg cairosvg
    manim slides
    vips openimageio gmic darktable fontforge libavif libjxl.bin oxipng
    gifsicle gifski ffmpegthumbnailer asciinema asciinema-agg
    (if host.system == "aarch64-darwin"
      then (import ./studio/signed-media.nix { inherit pkgs; }).obs-studio
      else if host.system == "x86_64-linux"
      then (import ./studio/linux-media.nix { inherit pkgs; }).obs-studio
      else obs-studio)
    (if host.isDarwin then (import ../../desktop/macos/managed-apps/source-bundles.nix { inherit pkgs; }).mpv
      else mpv)
    (if host.system == "aarch64-darwin" then import ./studio/vlc.nix { inherit pkgs; }
      else if host.isDarwin then vlc-bin else vlc)
  ]
  # The media profile already provides the Linux editors and owns FFmpeg.
  ++ lib.optionals host.isLinux [ handbrake kdePackages.glaxnimate ]
  ++ lib.optionals (host.system == "aarch64-darwin") (import ./studio/editors.nix { inherit pkgs; });
  external = [
    "OBS capture permissions for the selected screen, camera and microphone"
  ] ++ lib.optional host.isLinux "Select media with editors for Kdenlive and GIMP on Linux"
    ++ lib.optionals (host.system == "aarch64-darwin") [
      "macOS 14.4 or newer for Kdenlive"
      "Verify the signed VLC app with setup-vlc --check /Applications before running vlc"
    ];
}
