# Versioned vendor artifacts; Tailscale is deliberately not a profile package.
{ pkgs }:
let
  chatgptSource = pkgs.fetchurl {
    url = "https://persistent.oaistatic.com/codex-app-prod/ChatGPT-darwin-arm64-26.1218.102019.zip";
    sha256 = "83c14e62bf4930b4bdc5b4c9898b6d4db389dbd9c1c976a88b4837afef9372cd";
  };
  claudeSource = pkgs.fetchurl {
    url = "https://downloads.claude.ai/releases/darwin/universal/20.10192.1/Claude-b81958af7ad0348194b33c2aca8125a96c00cdf9.zip";
    sha256 = "7df1e1d02a05d8170906b8cc479861b04e3c0a70118644b841f3d96f7281f3c7";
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
in
assert pkgs.stdenv.hostPlatform.system == "aarch64-darwin";
rec {
  chatgpt = app "chatgpt" "26.1218.102019" chatgptSource;
  claude = app "claude-desktop" "20.10192.1" claudeSource;
  tailscaleInstaller = pkgs.fetchurl {
    url = "https://pkgs.tailscale.com/stable/Tailscale-${tailscaleVersion}-macos.pkg";
    sha256 = "f780fb344d96867fea5ba880237c632748454b100d13ac0fe8785d7fedb6859d";
  };
  tailscale = pkgs.runCommand "tailscale-installer-${tailscaleVersion}" {
    pname = "tailscale-installer";
    version = tailscaleVersion;
    src = tailscaleInstaller;
    meta = {
      description = "Pinned standalone installer for review before installing the system extension";
      homepage = "https://pkgs.tailscale.com/stable/";
      license = pkgs.lib.licenses.unfree;
      sourceProvenance = [ pkgs.lib.sourceTypes.binaryNativeCode ];
    };
  } ''
    mkdir -p "$out/share/tailscale"
    ln -s "$src" "$out/share/tailscale/Tailscale.pkg"
  '';
}
