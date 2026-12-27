# Containers on demand

`import ./containers { inherit pkgs; }` selects Podman, podman-compose, Skopeo and Dive. Use Podman for rootless local containers, Skopeo for inspecting or copying images between stores, and Dive to examine layer contents. The module adds a [Compose probe](compose.yaml) under `~/.local/share/utils/containers/`. It does not create a VM, change Docker contexts, enable a socket or start anything at login.

## Inspect first

On Linux check the host's rootless user namespace and storage configuration. On macOS [Podman needs a Linux VM](https://docs.podman.io/en/latest/markdown/podman-machine.1.html). Review `podman machine list` and `podman system connection list` before deciding which machine to use. Only for a new, approved machine run `podman machine init demo` (downloads and allocates storage), then `podman machine start demo`. Verify the selected connection before any operation. Stop it with `podman machine stop demo` when idle. Removing a machine can destroy its stored volumes.

Run `sh containers/test.sh` from the checkout root with Podman and podman-compose. It checks the default image, an override and the isolation settings. The test permits a local Podman version check and fails on an attempted engine command. No registry access is needed.

With a running engine, select a trusted local image with a shell and `/etc/os-release`. This separate example runs a temporary container. It disables image pulls and networking and prints `container-ok` on success.

```sh
podman run --rm --pull=never --network=none --read-only --cap-drop=all \
  --user 65534:65534 localhost/fixture:v1 /bin/sh -ec 'test -r /etc/os-release && echo container-ok'
```

[Podman Compose](https://docs.podman.io/en/latest/markdown/podman-compose.1.html) delegates to an external provider. Select one explicitly when multiple implementations are installed. Check the resolved configuration before starting a project.

```sh
PODMAN_COMPOSE_PROVIDER=podman-compose PROBE_IMAGE=localhost/fixture:v1 \
  podman compose -f containers/compose.yaml config
```

## Compatibility choices

- `withDockerClient = true;` adds the Docker CLI and Docker Compose. There is no Docker daemon or global alias. Docker-specific builds and API calls need project-level tests. For a [running Mac VM](https://docs.podman.io/en/latest/markdown/podman-machine-inspect.1.html), use the scoped command below. For an existing Linux [rootless Podman socket](https://docs.podman.io/en/latest/markdown/podman-system-service.1.html), use `$XDG_RUNTIME_DIR/podman/podman.sock`. Socket access grants control of the engine. Keep it private.
- `withAppleContainer = true;` adds [Apple container](https://github.com/apple/container) on Apple silicon. Upstream supports macOS 26 and newer. Check the OS independently since the Nix system name only identifies the architecture and platform. Its VM lifecycle and image store are separate. Start and stop that runtime explicitly with `container system start` and `container system stop` when selected.

```sh
socket=$(podman machine inspect --format '{{.ConnectionInfo.PodmanSocket.Path}}' demo) &&
  test -S "$socket" &&
  env -u DOCKER_CONTEXT -u DOCKER_TLS_VERIFY -u DOCKER_CERT_PATH \
    DOCKER_HOST="unix://$socket" docker version
```

Removing this module removes the managed tools and probe through the consumer's normal update. Keep VM data, volumes and registry credentials under separate lifecycle management.
