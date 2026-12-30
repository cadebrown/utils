{ pkgs }:
assert pkgs.stdenv.hostPlatform.system == "aarch64-darwin";
pkgs.code-cursor.overrideAttrs (_: {
  version = "3.36.19";
  sourceRoot = "Grok Build.app";
  # This release moved ripgrep from @vscode to @cursor.
  postPatch = ''
    chmod +x Contents/Resources/app/node_modules/@cursor/ripgrep-darwin-arm64/bin/rg
  '';
  src = pkgs.fetchurl {
    url = "https://downloads.cursor.com/production/f95ea8356c851019b59cc1c68184dccdb45b10a9/darwin/arm64/GrokBuild-darwin-arm64.dmg";
    hash = "sha256-FuX9f2fp/pGHr94Rm2UP6IJQLCP0jbLNd/pDvvKW0Rg=";
  };
})
