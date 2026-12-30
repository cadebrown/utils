# Monitoring starter

Import `default.nix` with `{ inherit pkgs; }` to obtain the btop package and home-relative config contents. Copy the configuration to `~/.config/btop/btop.conf` after backing up any existing file. It displays CPU, memory, network and processes, uses decimal sizes, and includes non-physical and non-fstab filesystems. Adjust `disks_filter` locally to select mounts. For supported GPU builds, add `gpu0` to `shown_boxes` and choose an appropriate btop package with GPU support. PCIe speed polling is disabled to avoid needless GPU activity; the config does not select a GPU model or mount points. Remove or edit the file to restore your preferences.

The module takes `acceleration = "cuda"` to select NVML and the first GPU box together. Set `mounts` to a list of mount paths and `gpuLabel` to a short display name. The host selects these independently. Verify the mount list and idle behavior on the machine before relying on them.

## Local cooling readings

`ipmi-sensors.jq` translates a local `ipmitool sensor list` stream into Prometheus text format. For example, use this on a Linux host with a working local IPMI device and appropriate read permissions.

```sh
set -o pipefail
ipmitool -I open sensor list |
  jq -Rrse --arg prefix board --argjson minRpm '{"Fan 1":600}' -f monitoring/ipmi-sensors.jq
```

Choose minimum speeds from the actual board’s requirements. A configured fan below its threshold or missing from an otherwise valid sample reports `fan_ok` as zero. A measured zero remains a real RPM reading. The parser rejects ambiguous labels, negative speeds and absent measurement classes. Use a temporary file and atomic rename for [node exporter](https://github.com/prometheus/node_exporter#textfile-collector). Monitor the age of the last successful sample separately in case the reader fails. Run `sh monitoring/test-ipmi.sh` for hardware-free fixtures.
