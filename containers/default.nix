{
  pkgs,
  withAppleContainer ? false,
  withDockerClient ? false,
  ...
}:
assert pkgs.lib.assertMsg (!withAppleContainer || pkgs.stdenv.hostPlatform.system == "aarch64-darwin")
  "Apple container requires Apple silicon and a supported macOS version";
{
  packages = with pkgs; [
    podman
    podman-compose
    skopeo
    dive
  ]
  ++ lib.optional withAppleContainer container
  ++ lib.optionals withDockerClient [ docker-client docker-compose ];

  files.".local/share/utils/containers/compose.yaml" = builtins.readFile ./compose.yaml;
}
