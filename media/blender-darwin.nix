{ lib, stdenvNoCC, fetchurl, makeWrapper, undmg }:
stdenvNoCC.mkDerivation (final: {
  pname = "blender";
  version = "5.3.1";
  src = let
    release = "release/Blender${lib.versions.majorMinor final.version}";
    file = "${release}/blender-${final.version}-macos-arm64.dmg";
  in fetchurl {
    urls = [
      "https://download.blender.org/${file}"
      "https://mirrors.dotsrc.org/blender/${file}"
    ];
    hash = "sha256-BgM/i1eofcKc2TrQBGy5uKq/3MfwNBS/MdZSZw2nKI8=";
  };

  nativeBuildInputs = [ undmg makeWrapper ];
  sourceRoot = ".";
  # Preserve the signed bundle and all of its bundled libraries.
  dontFixup = true;
  installPhase = ''
    runHook preInstall
    mkdir -p "$out/Applications" "$out/bin"
    cp -R Blender.app "$out/Applications/"
    # Keep first launch from regenerating signed Python bytecode in the bundle.
    chmod -R a-w "$out/Applications/Blender.app"
    # A symlink breaks Blender's relative lookup of Python and bundled assets.
    makeWrapper "$out/Applications/Blender.app/Contents/MacOS/Blender" "$out/bin/blender"
    runHook postInstall
  '';
  doInstallCheck = true;
  installCheckPhase = ''
    runHook preInstallCheck
    export HOME="$TMPDIR"
    test -x "$out/bin/blender"
    "$out/bin/blender" --version > "$TMPDIR/version.txt"
    grep -Fx "Blender ${final.version}" "$TMPDIR/version.txt"
    "$out/bin/blender" --background --factory-startup --disable-autoexec \
      --python-exit-code 1 --python-expr 'import bpy, encodings; assert bpy.app.background'
    runHook postInstallCheck
  '';
  meta = {
    description = "Blender's upstream Apple silicon application and command-line entry point";
    homepage = "https://www.blender.org/";
    license = lib.licenses.gpl2Plus;
    platforms = [ "aarch64-darwin" ];
    mainProgram = "blender";
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
  };
})
