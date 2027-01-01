# x86_64 Linux editor only. Keep the stock desktop files, wrappers, dependency
# patching and updater removal. Revisit when nixpkgs reaches this release.
{ pkgs }:
let
  base = pkgs.code-cursor;
  version = "3.37.9";
  source = pkgs.fetchurl {
    url = "https://downloads.cursor.com/production/7dd8d6c50e5b31703f6680c0f888041fe403ee92/linux/x64/Cursor-${version}-x86_64.AppImage";
    hash = "sha256-DuXiYeWyuRNItHzyBd5Q7cn/xg7MUuLOY3fogFCQBRo=";
  };
  image = pkgs.appimageTools.extract {
    inherit version;
    inherit (base) pname;
    src = source;
  };
  addMime = "/^Keywords=/a MimeType=application/x-cursor-workspace;";
  mergeMime = "s|^MimeType=|MimeType=application/x-cursor-workspace;|";
  oldRg = "@vscode/ripgrep/bin/rg";
  newRg = "@cursor/ripgrep-linux-x64/bin/rg";
in
assert pkgs.stdenv.hostPlatform.system == "x86_64-linux";
if pkgs.lib.versionAtLeast base.version version then base else
base.overrideAttrs (old: {
  inherit version;
  meta = old.meta // { mainProgram = "grok-build"; };
  src = image;
  sourceRoot = "${image.name}/usr/share/cursor";
  # The launcher now resolves a platform-specific ripgrep package.
  postPatch =
    assert pkgs.lib.hasInfix oldRg old.postPatch || throw "Review the upstream Cursor ripgrep hook";
    builtins.replaceStrings [ oldRg ] [ newRg ] old.postPatch;
  # Stock nixpkgs adds a second MimeType key to its generated desktop entry.
  # Preserve the general types, the stable entry ID and the cursor command.
  preFixup =
    assert pkgs.lib.hasInfix addMime old.preFixup || throw "Review the upstream Cursor MIME hook";
    builtins.replaceStrings [ addMime ] [ mergeMime ] old.preFixup + ''
      desktop="$out/share/applications/cursor.desktop"
      substituteInPlace "$desktop" \
        --replace-fail "Name=Cursor" "Name=Grok Build" \
        --replace-fail "Exec=cursor " "Exec=grok-build " \
        --replace-fail "Keywords=vscode" "Keywords=cursor;Grok Build;vscode;" \
        --replace-fail "StartupWMClass=cursor" "StartupWMClass=Cursor"
      test "$(grep -c '^MimeType=' "$desktop")" = 1
      grep -q '^MimeType=application/x-cursor-workspace;application/x-code-workspace;' "$desktop"
      ${pkgs.buildPackages.desktop-file-utils}/bin/desktop-file-validate "$desktop"
    '';
  postInstall = (old.postInstall or "") + ''
    app="$out/lib/cursor/resources/app"
    jq -e --arg version "${version}" '
      .version == $version and .applicationName == "cursor" and .nameDisplay == "Grok Build"
      and .quality == "stable" and .dataFolderName == ".cursor"
      and .updateUrl == null and .backupUpdateUrl == null
    ' "$app/product.json" >/dev/null
    test -x "$out/bin/cursor"
    test "$out/bin/cursor" -ef "$out/lib/cursor/bin/cursor"
    test -x "$out/lib/cursor/bin/grok-build"
    cmp "$out/lib/cursor/bin/cursor" "$out/lib/cursor/bin/grok-build"
    ln -sfn ../lib/cursor/bin/grok-build "$out/bin/cursor"
    test "$app/node_modules/${newRg}" -ef "${pkgs.ripgrep}/bin/rg"
    test -f "$out/share/mime/packages/cursor-workspace.xml"
    test ! -e "$out/lib/cursor/resources/appimageupdatetool.AppImage"
  '';
  # Share the single nixpkgs GApps wrapper after its fixup hook has run.
  postFixup = (old.postFixup or "") + ''
    ln -s cursor "$out/bin/grok-build"
    test "$out/bin/grok-build" -ef "$out/bin/cursor"
  '';
})
