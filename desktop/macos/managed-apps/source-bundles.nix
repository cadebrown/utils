# Nixpkgs builds these open-source programs locally. Complete the bundle
# signatures after the final executable and resources are in place.
{ pkgs }:
let
  finalize = package: app:
    pkgs.runCommand package.name {
      inherit (package) meta version;
      pname = pkgs.lib.getName package;
      nativeBuildInputs = [ pkgs.rcodesign ];
      passthru.workstationReference = package;
    } ''
      mkdir -p "$out/Applications"
      cp -R ${package}/bin "$out/bin"
      for item in ${package}/*; do
        case "$(basename "$item")" in
          bin|Applications) continue ;;
        esac
        ln -s "$item" "$out/"
      done
      bundle="$out/Applications/${app}.app"
      # mpv's wrapped bundle otherwise links to the unwrapped signature.
      cp -RL "${package}/Applications/${app}.app" "$bundle"
      chmod -R u+w "$bundle"
      # Nixpkgs ships empty placeholders in mpv's executable directory.
      # The signing tool skips them while macOS requires a seal for each file.
      find "$bundle/Contents/MacOS" -type f -name .gitkeep -empty -delete
      rcodesign sign "$bundle"
    '';
in
assert pkgs.stdenv.hostPlatform.isDarwin;
{
  zed-editor = finalize pkgs.zed-editor "Zed";
  mpv = finalize pkgs.mpv "mpv";
  tigervnc = finalize pkgs.tigervnc "TigerVNC";
}
