{ pkgs }:
let
  direct = args: assert pkgs.stdenv.hostPlatform.system == "aarch64-darwin"; pkgs.stdenvNoCC.mkDerivation {
    pname = args.name;
    inherit (args) version;
    src = args.image;
    nativeBuildInputs = [ pkgs.undmg pkgs.makeWrapper ];
    sourceRoot = ".";
    dontFixup = true;
    installPhase = ''
      runHook preInstall
      mkdir -p "$out/Applications" "$out/bin"
      cp -R ${pkgs.lib.escapeShellArg args.appName} "$out/Applications/"
      executable="$out/Applications/${args.appName}/Contents/MacOS/${args.executable}"
      test -x "$executable"
      makeWrapper "$executable" "$out/bin/${args.tool}"
      runHook postInstall
    '';
    meta = args.meta // { mainProgram = args.tool; };
  };

in
{
  obs-studio = direct rec {
    name = "obs-studio";
    version = "33.1.0";
    appName = "OBS.app";
    tool = "obs";
    executable = "OBS";
    image = pkgs.fetchurl {
      url = "https://github.com/obsproject/obs-studio/releases/download/${version}/OBS-Studio-${version}-macOS-Apple.dmg";
      hash = "sha256-yIH5Gbn15E9QIYKIKPUZ7n0I9KGzv4akLFSV8waqM6I=";
    };
    meta = {
      description = "Signed OBS Studio Apple silicon application";
      homepage = "https://obsproject.com/";
      license = pkgs.lib.licenses.gpl2Plus;
      platforms = [ "aarch64-darwin" ];
      sourceProvenance = [ pkgs.lib.sourceTypes.binaryNativeCode ];
    };
  };
  inkscape = direct {
    name = "inkscape";
    version = "1.4.4";
    appName = "Inkscape.app";
    tool = "inkscape";
    executable = "inkscape";
    image = pkgs.fetchurl {
      url = "https://media.inkscape.org/dl/resources/file/Inkscape-1.4.4_arm64.dmg";
      hash = "sha256-6sypSrAeWUZ83VRSooZ8NzRFD5pM+zNGlWzJsH808/E=";
    };
    meta = {
      description = "Signed Inkscape Apple silicon application";
      homepage = "https://inkscape.org/";
      license = pkgs.lib.licenses.gpl2Plus;
      platforms = [ "aarch64-darwin" ];
      sourceProvenance = [ pkgs.lib.sourceTypes.binaryNativeCode ];
    };
  };
  audacity = direct {
    name = "audacity";
    version = "4.0.2";
    appName = "Audacity 4.app";
    tool = "audacity";
    executable = "audacity";
    image = pkgs.fetchurl {
      url = "https://github.com/audacity/audacity/releases/download/Audacity-4.0.2/audacity-macOS-4.0.2-arm64.dmg";
      hash = "sha256-/UYtpiBMv5dYtEx84cKdX+XKtPMbowjTPBJfGxcEAcM=";
    };
    meta = {
      description = "Signed Audacity Apple silicon application";
      homepage = "https://www.audacityteam.org/";
      license = pkgs.lib.licenses.AND (with pkgs.lib.licenses; [ gpl2Plus gpl3Only cc-by-30 ]);
      platforms = [ "aarch64-darwin" ];
      sourceProvenance = [ pkgs.lib.sourceTypes.binaryNativeCode ];
    };
  };
}
