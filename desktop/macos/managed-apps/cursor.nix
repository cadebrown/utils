{ pkgs }:
assert pkgs.stdenv.hostPlatform.system == "aarch64-darwin";
pkgs.code-cursor.overrideAttrs (_: {
  version = "3.37.9";
  sourceRoot = "Grok Build.app";
  # The vendor ships ripgrep under @cursor instead of @vscode.
  postPatch = ''
    chmod +x Contents/Resources/app/node_modules/@cursor/ripgrep-darwin-arm64/bin/rg
  '';
  src = pkgs.fetchurl {
    url = "https://downloads.cursor.com/production/7dd8d6c50e5b31703f6680c0f888041fe403ee92/darwin/arm64/GrokBuild-darwin-arm64.dmg";
    hash = "sha256-6D9hASqHSVZB/TbHNyZMyMfBAStK/zCSLIZ+62T9JRs=";
  };
})
