# Services

`setup services` reads a local JSON inventory, shows local manager state where
available, and leaves health checks untested. It never discovers a checkout or
opens an SSH connection. Select the manifest with `SETUP_SERVICES`, or place it
at `~/.config/setup/services.json`. `setup services --json` emits an array of
rows with `id`, `name`, `kind`, `state`, `check`, and `next` strings.

```json
{"schemaVersion":1,"services":[
  {"id":"sample","name":"Sample worker","kind":"user","state":"existing",
   "next":"Inspect the journal if the worker fails.","adapter":"systemd",
   "unit":"sample.service","health":{"tcp":"127.0.0.1:8000"}},
  {"id":"future","name":"Future deployment","kind":"infrastructure",
   "state":"planned","next":"Review the deployment plan."}
]}
```

`kind` is `user`, `system`, or `infrastructure`. Inventory `state` is
`existing`, `planned`, or `unmanaged`; the first is not itself proof of a
running service. Only existing local user/system entries may specify an
`adapter` and `unit`, together. Adapters are `systemd` and `launchd`; a
mismatched platform or inaccessible manager reports unavailable. An existing
entry without an adapter has unknown local state. launchd reports unknown even
when its service target exists because Apple does not provide a stable
machine-readable `print` format. The manifest is limited to 1 MiB and rejects duplicate identifiers and control characters. No credentials
or log contents belong in it.

`setup services check [id]` runs an explicitly configured check. A health entry
`{"tcp":"127.0.0.1:8000"}` connects to a numeric IP and port, with a
two-second timeout; a remote address contacts that endpoint. This proves TCP
reachability, not application health. Alternatively, `{"manager":true}`
checks whether the local manager knows the service: launchd's `print` command
must succeed, or systemd must report `LoadState=loaded`. A passing manager check
means **loaded**, not running or healthy. Set exactly one check per entry.

Checks report `passed`, `failed`, `unknown` (no check configured), `unavailable`
(manager cannot be inspected), or `untested` (planned or unmanaged). A targeted
check exits successfully only when it passes. An aggregate check fails if no
existing services were selected, or any existing service is not verified;
planned and unmanaged entries remain untested. `next` is operator guidance,
not a command.

`setup services logs ID` displays up to 100 local systemd journal entries.
For launchd, specify an optional `log_subsystem` in the entry to display the
last hour of matching macOS unified logs. A subsystem is not necessarily the
launchd label; an empty result does not mean the service has no logs. Logs can
contain sensitive data. `setup services start|stop|restart ID` prompts for the literal
`yes`, or accepts an explicit `--yes`. Controls are disabled unless an
existing local entry explicitly sets `"manage":true` in its manifest. Enable
this only for services you intend to operate, especially system services.
These operations use the invoking user's permissions and do not elevate or
install anything. For launchd, stop sends SIGTERM; service policy can restart
it. Use the native manager to recover or change its policy. These commands do
not adopt or operate remote infrastructure.

The adapters use [systemctl's machine-readable `show`](https://www.freedesktop.org/software/systemd/man/latest/systemctl.html),
[journalctl's unit filter](https://www.freedesktop.org/software/systemd/man/latest/journalctl.html),
and the locally installed `launchctl` interface (`man launchctl`). Manager
availability, permissions, and logging configuration vary by system.
