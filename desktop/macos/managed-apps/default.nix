# The Tailscale system app stays in /Applications. The profile supplies its
# CLI entry point and the standalone installer for a reviewed upgrade.
{ pkgs }:
let
  chatgptSource = pkgs.fetchurl {
    url = "https://persistent.oaistatic.com/codex-app-prod/ChatGPT-darwin-arm64-26.1218.102019.zip";
    sha256 = "83c14e62bf4930b4bdc5b4c9898b6d4db389dbd9c1c976a88b4837afef9372cd";
  };
  claudeVersion = "20.12914.0";
  claudeSource = pkgs.fetchurl {
    url = "https://downloads.claude.ai/releases/darwin/arm64/${claudeVersion}/Claude-c0a659259ee1fa5e00247be63d1a97ab0588ab31.zip";
    sha256 = "fc80d8eb812dae3951bd543e039d538d581022aac8cf0526b0bde601c670dc50";
  };
  app = name: version: src: pkgs.runCommand "${name}-${version}" {
    inherit version src;
    pname = name;
    meta = {
      license = pkgs.lib.licenses.unfree;
      sourceProvenance = [ pkgs.lib.sourceTypes.binaryNativeCode ];
      platforms = [ "aarch64-darwin" ];
    };
    nativeBuildInputs = [ pkgs.unzip ];
  } ''
    mkdir -p "$out/Applications"
    cd "$out/Applications"
    unzip -q ${src}
  '';
  tailscaleVersion = "1.106.7";
  tailscaleCli = import ./tailscale-cli.nix { inherit pkgs; };
in
assert pkgs.stdenv.hostPlatform.system == "aarch64-darwin";
rec {
  chatgpt = app "chatgpt" "26.1218.102019" chatgptSource;
  claude = app "claude-desktop" claudeVersion claudeSource;
  tailscaleInstaller = pkgs.fetchurl {
    url = "https://pkgs.tailscale.com/stable/Tailscale-${tailscaleVersion}-macos.pkg";
    sha256 = "f780fb344d96867fea5ba880237c632748454b100d13ac0fe8785d7fedb6859d";
  };
  tailscale = pkgs.runCommand "tailscale-installer-${tailscaleVersion}" {
    pname = "tailscale-installer";
    version = tailscaleVersion;
    src = tailscaleInstaller;
    meta = {
      description = "Tailscale system app CLI and staged standalone installer";
      homepage = "https://pkgs.tailscale.com/stable/";
      license = pkgs.lib.licenses.unfree;
      sourceProvenance = [ pkgs.lib.sourceTypes.binaryNativeCode ];
    };
  } ''
    mkdir -p "$out/share/tailscale" "$out/bin"
    ln -s ${tailscaleCli} "$out/bin/tailscale"
    ln -s "$src" "$out/share/tailscale/Tailscale.pkg"
  '';
}
