{
  pkgs,
  skillRoots ? [ ".agents" ],
  withEditors ? true,
  withReaper ? false,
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
  ++ lib.optionals withEditors ([ audacity inkscape ]
    ++ lib.optional (lib.meta.availableOn platform blender) blender
    ++ lib.optionals platform.isLinux [ kdePackages.kdenlive gimp krita ])
  ++ lib.optional withReaper reaper;

  inherit (skills) files;
  skillDescriptions = skills.descriptions;
}
