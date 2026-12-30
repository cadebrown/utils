{
  pkgs,
  withAppleContainer ? false,
  withDockerClient ? false,
  withQemu ? false,
  ...
}:
let
  # Keep the standalone executable and the client plugin on the same release.
  buildx = if pkgs.lib.versionAtLeast pkgs.docker-buildx.version "0.39.1"
    then pkgs.docker-buildx
    else pkgs.docker-buildx.overrideAttrs (final: _: {
      version = "0.39.1";
      src = pkgs.fetchFromGitHub {
        owner = "docker";
        repo = "buildx";
        tag = "v${final.version}";
        hash = "sha256-IAPiRh+1/YvJFFmO+v3g9BmBH/nR9tA8AiCPnQifRhg=";
      };
    });
  client = pkgs.docker-client.override { docker-buildx = buildx; };
in
assert pkgs.lib.assertMsg (!withAppleContainer || pkgs.stdenv.hostPlatform.system == "aarch64-darwin")
  "Apple container requires Apple silicon and a supported macOS version";
{
  packages = with pkgs; [
    (pkgs.extend (import ./gfxstream-darwin-overlay.nix)).podman
    podman-compose
    skopeo
    dive
  ]
  ++ lib.optional withAppleContainer container
  ++ lib.optional withQemu qemu
  ++ lib.optionals withDockerClient [ client docker-compose buildx ];

  files.".local/share/utils/containers/compose.yaml" = builtins.readFile ./compose.yaml;
}
