# One upstream release for the CLI and the separately approved desktop install.
# Only extract the command and its companion libraries. No second searchable app.
{ pkgs }:
let
  release = (import ./vendor-pins.nix).ollama;
  inherit (release) version;
  src = pkgs.fetchurl { inherit (release) url sha256; };
in
assert pkgs.stdenv.hostPlatform.system == "aarch64-darwin";
pkgs.runCommand "ollama-${version}" {
  inherit version src;
  pname = "ollama";
  meta = {
    description = "Ollama CLI from the pinned Mac desktop archive";
    homepage = "https://docs.ollama.com/macos";
    license = pkgs.lib.licenses.unfree;
    sourceProvenance = [ pkgs.lib.sourceTypes.binaryNativeCode ];
    mainProgram = "ollama";
    platforms = [ "aarch64-darwin" ];
  };
} ''
  mkdir -p "$out/bin" "$out/libexec" "$out/share/ollama"
  ${pkgs.unzip}/bin/unzip -q "$src" 'Ollama.app/Contents/Resources/*'
  mv Ollama.app/Contents/Resources "$out/libexec/ollama"
  test -x "$out/libexec/ollama/ollama"
  test -x "$out/libexec/ollama/llama-server"
  ln -s ../libexec/ollama/ollama "$out/bin/ollama"
  ln -s "$src" "$out/share/ollama/Ollama-darwin.zip"
''
