{ pkgs }:
let
  platform = pkgs.stdenv.hostPlatform;
  mac = import ../macos/managed-apps/source-bundles.nix { inherit pkgs; };
  # Use the foreground executable. The nixpkgs macOS wrapper calls open(1)
  # and returns immediately, which would tear down the SSH connection.
  viewer = if platform.isDarwin
    then "${mac.tigervnc}/Applications/TigerVNC.app/Contents/MacOS/vncviewer"
    else "${pkgs.tigervnc}/bin/vncviewer";
  ssh = if platform.isDarwin then "/usr/bin/ssh" else "${pkgs.openssh}/bin/ssh";
in
assert platform.isDarwin || platform.isLinux;
pkgs.writeShellApplication {
  name = "agent-desktop-view";
  runtimeInputs = [ pkgs.coreutils ];
  text = ''
    readonly ssh="${ssh}"
    readonly viewer="${viewer}"
    readonly viewerPath="${pkgs.lib.makeBinPath [ pkgs.coreutils pkgs.bash ]}"
    readonly linux=${pkgs.lib.boolToString platform.isLinux}
    ${builtins.readFile ./view.sh}
  '';
  meta = {
    description = "View one headless Linux desktop over a private SSH socket";
    platforms = pkgs.lib.platforms.darwin ++ pkgs.lib.platforms.linux;
  };
}
