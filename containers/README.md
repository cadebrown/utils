# Containers on demand

`import ./containers { inherit pkgs; }` selects Podman, podman-compose, Skopeo and Dive. Use Podman for rootless local containers, Skopeo for inspecting or copying images between stores, and Dive to examine layer contents. The module adds a [Compose probe](compose.yaml) under `~/.local/share/utils/containers/`. It does not create a VM, change Docker contexts, enable a socket or start anything at login.

For gfxstream 0.1.2 on macOS, the Podman package uses a scoped build fix. Its video conversion code treats the opaque `IOSurfaceRef` as the reference it already is. This retains the graphics backend. The fix is inactive on Linux and other gfxstream versions. Consumers that need the same dependency elsewhere can apply `import ./containers/gfxstream-darwin-overlay.nix` to their package set. Remove the workaround when the pinned package no longer needs it.

## Choose the client and engine

With `withDockerClient = true;` the profile supplies the actual `docker` client and Compose. Keep `virtualisation.podman.dockerCompat` disabled on NixOS for this combination. A familiar command name can otherwise point to a different engine. Check `command -v docker`, `command -v podman` and the [selected Docker context](https://docs.docker.com/engine/manage-resources/contexts/) before a write.

On macOS, [Colima](https://colima.run/docs/) can provide a Linux VM running the Docker engine. Podman and Apple’s `container` manage separate environments. Switching clients does not migrate databases, named volumes or images. Preserve an existing VM until its data has been reviewed and restored independently.

The optional Docker client uses the same Buildx and Compose packages as the standalone commands. On older pins this profile brings Buildx up to [0.39.1](https://github.com/docker/buildx/releases/tag/v0.39.1). Review `~/.docker/cli-plugins` for links to a previous package manager. Check `docker buildx version` and `docker compose version` before retiring them. Keep engine data and contexts separate from the choice of CLI.

## Inspect first

On Linux check the host's rootless user namespace and storage configuration. On macOS [Podman needs a Linux VM](https://docs.podman.io/en/latest/markdown/podman-machine.1.html). Review `podman machine list` and `podman system connection list` before deciding which machine to use. Only for a new, approved machine run `podman machine init demo` (downloads and allocates storage), then `podman machine start demo`. Verify the selected connection before any operation. Stop it with `podman machine stop demo` when idle. Removing a machine can destroy its stored volumes.

Run `sh containers/test.sh` from the checkout root with Podman and podman-compose. It checks the default image, an override and the isolation settings. The test permits a local Podman version check and fails on an attempted engine command. Add `--docker` when using the Docker client profile to check plugin resolution and offline Compose rendering in a temporary home. No registry access is needed.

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
