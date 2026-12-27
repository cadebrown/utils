#!/bin/sh
# Check composition without pulling an image, starting a VM or contacting a daemon.
set -eu
here=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cd "$work"
export HOME="$work" XDG_CONFIG_HOME="$work/config" XDG_DATA_HOME="$work/data"
PODMAN_BIN=$(command -v podman)
export PODMAN_BIN
# Fail if the provider tries to query the engine while resolving the example.
cat >podman <<'SH'
#!/bin/sh
if [ "$1" = --version ]; then exec "$PODMAN_BIN" --version; fi
touch "$HOME/engine-contact"
exit 1
SH
chmod +x podman
export PATH="$work:$PATH"
cp "$here/compose.yaml" 'test compose.yaml'
podman-compose -f 'test compose.yaml' config >default.yaml
PROBE_IMAGE=localhost/fixture:v1 podman-compose -f 'test compose.yaml' config >custom.yaml
grep -q 'docker.io/library/alpine:3.22' default.yaml
grep -q 'localhost/fixture:v1' custom.yaml
grep -q 'pull_policy: never' custom.yaml
grep -q 'network_mode: none' custom.yaml
test ! -e engine-contact
echo 'Offline Compose default and override checks passed'
