{ pkgs }:
let
  inherit (pkgs) lib;
  version = "11.0";
  runtimeVersion = "153.9.0";
  # The pinned source build still uses end-of-life Firefox ESR 140.
  # Keep the official ESR 153 bundles intact, including their signatures.
  release = file: hash: pkgs.fetchurl {
    url = "https://download.zotero.org/client/release/${version}/Zotero-${version}${file}";
    inherit hash;
  };
  meta = {
    homepage = "https://www.zotero.org/";
    changelog = "https://www.zotero.org/support/changelog";
    license = lib.licenses.agpl3Only;
    platforms = [ "aarch64-darwin" "x86_64-linux" ];
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
    mainProgram = "zotero";
  };
  linuxArchive = release "_linux-x86_64.tar.xz" "sha256-twGzocI1AJghFySofcOdyxXjcEaugYtf9wENe1RUB7o=";
  linuxApp = pkgs.runCommand "zotero-bundle-${version}" { nativeBuildInputs = [ pkgs.xz ]; } ''
    mkdir -p "$out"
    tar -xJf ${linuxArchive} --strip-components=1 -C "$out"
    test -x "$out/zotero"
    test -x "$out/zotero-bin"
    grep -Fx "Version=${version}" "$out/app/application.ini"
    grep -Fx "Milestone=${runtimeVersion}" "$out/platform.ini"
  '';
in
if pkgs.stdenv.hostPlatform.isDarwin then
  pkgs.stdenvNoCC.mkDerivation {
    pname = "zotero";
    inherit version meta;
    src = release ".dmg" "sha256-X5rdo8uqBoVxPXQIoDMoqlOVtuYeTfp8BVPoJ2RXSyI=";
    nativeBuildInputs = [ pkgs.undmg pkgs.makeWrapper ];
    sourceRoot = ".";
    dontFixup = true;
    installPhase = ''
      mkdir -p "$out/Applications" "$out/bin"
      cp -R Zotero.app "$out/Applications/"
      makeWrapper "$out/Applications/Zotero.app/Contents/MacOS/zotero" "$out/bin/zotero"
    '';
    doInstallCheck = true;
    installCheckPhase = ''
      export HOME="$TMPDIR"
      # The launcher reports the Mozilla runtime version, not the app version.
      grep -Fx "Version=${version}" "$out/Applications/Zotero.app/Contents/Resources/app/application.ini"
      "$out/bin/zotero" --version | grep -F "${runtimeVersion}esr"
    '';
  }
else
  pkgs.buildFHSEnv {
    pname = "zotero";
    inherit version meta;
    runScript = "${linuxApp}/zotero";
    targetPkgs = p: with p; [
      adwaita-icon-theme alsa-lib at-spi2-core cairo curl dbus dbus-glib fontconfig
      freetype gdk-pixbuf glib gtk3 libGL libva libx11 libxcb libxcomposite libxcursor
      libxdamage libxext libxfixes libxi libxrandr libxrender libxtst pango pciutils
      pipewire speechd-minimal wayland
    ];
    extraInstallCommands = ''
      mkdir -p "$out/share/applications"
      sed -e 's|^Exec=.*|Exec=zotero -url %U|' -e 's|^Icon=.*|Icon=zotero|' \
        "${linuxApp}/zotero.desktop" > "$out/share/applications/zotero.desktop"
      for size in 32 64 128; do
        install -Dm444 "${linuxApp}/icons/icon$size.png" \
          "$out/share/icons/hicolor/''${size}x$size/apps/zotero.png"
      done
    '';
  }
