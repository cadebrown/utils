# Some upstream apps sign non-Mach-O files with extended attributes. Preserve
# these by keeping the image intact until an explicit copy outside the store.
{ pkgs, name, version, image, appName, appVersion, cdhash, tool, executable,
  command ? "setup-${name}", meta }:
let
  q = pkgs.lib.escapeShellArg;
  requirement = q ''cdhash H"${cdhash}"'';
  verify = pkgs.writeShellScript "verify-${name}" ''
    set -eu
    app=$1
    test -x "$app/Contents/MacOS"/${q executable}
    /usr/bin/codesign --verify --deep --strict -R=${requirement} "$app"
    actual=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$app/Contents/Info.plist")
    if [ "$actual" != ${q appVersion} ]; then
      echo "Unexpected app version: $actual" >&2
      exit 1
    fi
  '';
  wrapper = pkgs.writeShellScriptBin tool ''
    set -eu
    app=/Applications/${q appName}
    if ! ${verify} "$app"; then
      echo ${q "Check the signed ${appName} in /Applications with ${command} --check /Applications."} >&2
      exit 1
    fi
    exec "$app/Contents/MacOS"/${q executable} "$@"
  '';
  installer = pkgs.writeShellScriptBin command ''
    set -euo pipefail
    if [ "''${1-}" = --version ] && [ "$#" -eq 1 ]; then
      echo ${q "${command} ${version}"}
      exit 0
    fi
    if [ "''${1-}" = --check ] && [ "$#" -eq 2 ]; then
      exec ${verify} "$2"/${q appName}
    fi
    if [ "$#" -ne 1 ] || [[ "$1" == -* ]]; then
      echo ${q "Usage: ${command} [--check] EXISTING_DESTINATION_DIRECTORY"} >&2
      exit 2
    fi
    if [ "$(/usr/bin/id -u)" -eq 0 ]; then
      echo "Refusing to copy as root" >&2
      exit 1
    fi
    destination=$(cd -- "$1" && pwd -P)
    app="$destination"/${q appName}
    if [ -e "$app" ] || [ -L "$app" ]; then
      echo "Destination already exists: $app" >&2
      exit 1
    fi
    mountpoint=$(/usr/bin/mktemp -d "''${TMPDIR:-/tmp}/signed-image.XXXXXXXX")
    mounted=0
    cleanup() {
      if [ "$mounted" -eq 1 ]; then
        if [ "$modern" -eq 1 ]; then
          /usr/sbin/diskutil eject "$mountpoint" >/dev/null
        else
          /usr/bin/hdiutil detach "$mountpoint" >/dev/null
        fi
      fi
      /bin/rmdir "$mountpoint"
    }
    trap cleanup EXIT
    modern=0
    if /usr/sbin/diskutil image attach -help >/dev/null 2>&1; then
      modern=1
      /usr/sbin/diskutil image attach --readOnly --nobrowse --mountPoint "$mountpoint" ${image} >/dev/null
    else
      /usr/bin/hdiutil attach -readonly -nobrowse -mountpoint "$mountpoint" ${image} >/dev/null
    fi
    mounted=1
    source="$mountpoint"/${q appName}
    ${verify} "$source"
    # Reserve the destination before copying. Never replace an existing app.
    /bin/mkdir "$app"
    /usr/bin/ditto "$source" "$app"
    ${verify} "$app"
    echo "Verified $app (${appVersion})"
  '';
in
assert pkgs.stdenv.hostPlatform.system == "aarch64-darwin";
assert builtins.match "[a-f0-9]{40}" cdhash != null;
pkgs.runCommand "${name}-image-${version}" {
  pname = "${name}-image";
  inherit version;
  src = image;
  meta = meta // { mainProgram = command; };
} ''
  mkdir -p "$out/share/${name}" "$out/bin"
  ln -s ${image} "$out/share/${name}/image.dmg"
  ln -s ${installer}/bin/${command} "$out/bin/${command}"
  ln -s ${wrapper}/bin/${tool} "$out/bin/${tool}"
''
