{ pkgs }:
let
  inherit (pkgs) lib;
  # Preserve each signed app, including its own private Python and codec tools.
  editor = { pname, version, app, executable, url, hash, homepage, license, unpacker, unpack }:
    pkgs.stdenvNoCC.mkDerivation {
      inherit pname version;
      src = pkgs.fetchurl { inherit url hash; };
      nativeBuildInputs = [ unpacker pkgs.makeWrapper ];
      unpackPhase = ''
        runHook preUnpack
        ${unpack}
        runHook postUnpack
      '';
      dontFixup = true;
      installPhase = ''
        runHook preInstall
        mkdir -p "$out/Applications" "$out/bin"
        cp -R "${app}" "$out/Applications/"
        program="$out/Applications/${app}/Contents/MacOS/${executable}"
        test -x "$program"
        makeWrapper "$program" "$out/bin/${pname}"
        runHook postInstall
      '';
      meta = {
        inherit homepage license;
        mainProgram = pname;
        platforms = [ "aarch64-darwin" ];
        sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
      };
    };
in [
  (editor rec {
    pname = "kdenlive";
    version = "26.12.0";
    app = "kdenlive.app";
    executable = "kdenlive";
    homepage = "https://kdenlive.org/";
    license = lib.licenses.gpl3Only;
    url = "https://cdn.download.kde.org/stable/kdenlive/${lib.versions.majorMinor version}/macOS/kdenlive-${version}-arm64.dmg";
    hash = "sha256-zOgWiUJOzFqLcLpELUyL2354QnJPNnXdS37GkPqGC2U=";
    unpacker = pkgs.undmg;
    unpack = ''undmg "$src"'';
  })
  (editor rec {
    pname = "gimp";
    version = "3.2.8";
    app = "GIMP.app";
    executable = "gimp-${lib.versions.majorMinor version}";
    homepage = "https://www.gimp.org/";
    license = lib.licenses.gpl3Plus;
    url = "https://download.gimp.org/gimp/v${lib.versions.majorMinor version}/macos/gimp-${version}-arm64.dmg";
    hash = "sha256-BkBKN1EGt2E7o6FMfY2afL4YubnisgULty8xYsvPw5U=";
    unpacker = pkgs._7zz;
    # This APFS image contains a link to another link. 7-Zip refuses that
    # entry, so restore the exact signed target and check it stays in the app.
    unpack = ''
      link=GIMP.app/Contents/lib/Python.framework/Versions/3.14/Resources/Python.app/Contents/share
      7zz x -snld -y "$src" 'GIMP.app/*' "-x!$link"
      ln -s ../../../../../../../share "$link"
      test "$(realpath "$link")" = "$(realpath GIMP.app/Contents/Resources)"
    '';
  })
]
