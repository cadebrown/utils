{
  pkgs,
  skillRoots ? [ ".agents" ],
  withEditors ? true,
  unityChannel ? "stable",
  withReaper ? false,
  withSpotify ? false,
  withTeXLive ? false,
  ...
}:
let
  skills = import ../nix/skills.nix {
    roots = skillRoots;
    entries.blender-batch = {
      "SKILL.md" = builtins.readFile ./blender-batch/SKILL.md;
      "scripts/inventory.py" = builtins.readFile ./blender-batch/scripts/inventory.py;
    };
  };
  inherit (pkgs) lib;
  platform = pkgs.stdenv.hostPlatform;
  editors = if platform.system == "aarch64-darwin"
    then import ../development/groups/studio/signed-media.nix { inherit pkgs; }
    else if platform.system == "x86_64-linux" then {
      inherit (pkgs) inkscape;
      inherit (import ../development/groups/studio/linux-media.nix { inherit pkgs; }) audacity;
    }
    else pkgs;
  blenderPackage = if platform.system == "aarch64-darwin"
    then pkgs.callPackage ./blender-darwin.nix {}
    else pkgs.blender;
in
{
  packages = with pkgs; [
    ffmpeg-full
    mediainfo
    mkvtoolnix
    sox_ng
    flac
    imagemagick
    exiftool
    libwebp
    libheif
    resvg
    pngquant
    jpegoptim
    pandoc
    typst
    tectonic
    poppler-utils
    qpdf
    ghostscript
    tesseract
    ocrmypdf
  ]
  ++ lib.optional withTeXLive texliveFull
  ++ lib.optional (withEditors && platform.system == "aarch64-darwin")
    (pkgs.callPackage ./studio { inherit unityChannel; })
  ++ lib.optionals withEditors ([ editors.audacity editors.inkscape ]
    ++ lib.optional (lib.meta.availableOn platform blenderPackage) blenderPackage
    ++ lib.optionals platform.isLinux [ kdePackages.kdenlive gimp krita ])
  ++ lib.optional withSpotify (if platform.system == "aarch64-darwin"
    then pkgs.callPackage ./spotify.nix {} else pkgs.spotify)
  ++ lib.optional withReaper reaper;

  inherit (skills) files;
  skillDescriptions = skills.descriptions;
}
