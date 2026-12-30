{ pkgs }:
let
  inherit (pkgs) lib python3;
  ps = python3.pkgs;
  # Manim 0.22 removed write_to_movie. Slides 5.7.1 supports the new API.
  slides = if lib.versionAtLeast ps.manim-slides.version "5.7.1" then ps.manim-slides
    else ps.manim-slides.overridePythonAttrs (old: {
      version = "5.7.1";
      src = pkgs.fetchPypi {
        pname = "manim_slides";
        version = "5.7.1";
        hash = "sha256-0sav57DLsvRnlDkwSVP7NWOx+OgY+JY+pFS6bbFkHvQ=";
      };
      dependencies = old.dependencies ++ [ ps.av ps.platformdirs ];
      pythonRemoveDeps = [ ];
      pythonRelaxDeps = [ ];
      meta = old.meta // {
        changelog = "https://github.com/jeertmans/manim-slides/releases/tag/v5.7.1";
      };
    });
  # PySide6 avoids building Qt WebEngine on macOS. Give the Python child
  # process started by `manim-slides render` access to both modules.
  binding = if pkgs.stdenv.hostPlatform.isDarwin then "pyside6-full" else "pyqt6-full";
  runtime = python3.withPackages (_: [ slides ] ++ slides.optional-dependencies.${binding});
in
pkgs.runCommand "manim-slides-${slides.version}" {
  nativeBuildInputs = [ pkgs.makeWrapper ];
  passthru.workstationReference = slides;
  inherit (slides) meta;
} ''
  makeWrapper ${runtime}/bin/manim-slides "$out/bin/manim-slides" \
    ${lib.escapeShellArgs ps.manim.makeWrapperArgs}
''
