{ pkgs }:
assert pkgs.stdenv.hostPlatform.system == "aarch64-darwin";
pkgs.code-cursor.overrideAttrs (old: {
  version = "3.37.9";
  sourceRoot = "Grok Build.app";
  meta = old.meta // {
    mainProgram = "grok-build";
    mainDarwinApp = "Grok Build.app";
  };
  # Keep a single, unmodified signed bundle. Both launchers must resolve to
  # the same editor, including when the containing app path has a space.
  installPhase = ''
    runHook preInstall
    app="$out/Applications/Grok Build.app"
    mkdir -p "$app" "$out/bin"
    cp -r ./* "$app/"
    bin="$app/Contents/Resources/app/bin"
    test -x "$bin/grok-build"
    cmp "$bin/cursor" "$bin/grok-build"
    ln -s "$bin/grok-build" "$out/bin/grok-build"
    ln -s grok-build "$out/bin/cursor"
    runHook postInstall
  '';
  # The vendor ships ripgrep under @cursor instead of @vscode.
  postPatch = ''
    chmod +x Contents/Resources/app/node_modules/@cursor/ripgrep-darwin-arm64/bin/rg
  '';
  src = pkgs.fetchurl {
    url = "https://downloads.cursor.com/production/7dd8d6c50e5b31703f6680c0f888041fe403ee92/darwin/arm64/GrokBuild-darwin-arm64.dmg";
    hash = "sha256-6D9hASqHSVZB/TbHNyZMyMfBAStK/zCSLIZ+62T9JRs=";
  };
})
