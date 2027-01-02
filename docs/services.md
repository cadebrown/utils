# Services

`setup services` reads selected jobs on this machine and leaves health checks
untested. It never looks for a checkout or opens SSH. Keep service details in
`~/.config/setup/services.json`, or set `SETUP_SERVICES` to preview a different
file. Keep credentials and raw logs out of it. The file must be a regular file
of at most 1 MiB. Service IDs must be unique.

For a staged upgrade, install the new manifest at `~/.config/setup/services.v2.json`.
This client checks that path first. Earlier clients continue to use
`services.json`. A malformed or dangling versioned file stops discovery.
An explicit `SETUP_SERVICES` selection takes precedence over both names.

## Observe the same job on different machines

Use a version 2 manifest to give a service local job names for each platform.
An optional `host` limits a job to one short hostname. Matching ignores case
and the machine's domain suffix. A missing hostname cannot match a host-specific
job. Only matching jobs appear in the report or count toward a check.

```json
{"schemaVersion":2,"services":[
  {"id":"history","name":"Local history","kind":"user","state":"existing",
   "on":{"macos":{"unit":"example.history"},"linux":{"unit":"history.service"}},
   "health":{"running":true},"next":"Check the age of the index."},
  {"id":"menu","name":"Menu app","kind":"user","state":"existing",
   "on":{"macos":{"host":"sample","unit":"example.open-menu",
                   "executable":"Applications/Example.app/Contents/MacOS/Example"}},
   "health":{"running":true},"next":"Check the visible menu item."}
]}
```

Save the example as `candidate.json` and replace the sample names with the local
ones. Try both commands before replacing an older manifest.

```sh
SETUP_SERVICES=./candidate.json setup services --json
SETUP_SERVICES=./candidate.json setup services --json check history
```

The first command can show `running` with `check` still set to `untested`. The
second explicitly checks for running evidence. Use `{"manager":true}` instead
for jobs that only need to be loaded, such as on-demand agents.

| Source | Evidence |
| --- | --- |
| macOS user job | An exact label with a positive PID in the current user's `launchctl list` indicates a running job. A loaded job without a PID is idle or has a previous failure. |
| macOS login app | The launcher can finish while the app stays open. Specify the exact executable relative to the user’s home directory. A running check requires both a loaded login job and the selected process. Helpers and other copies do not count. A running app without its job appears as `app-only`. |
| Linux user or system job | The manager must report a loaded, active unit in the running substate with a positive main PID. A timer or completed one-shot can be active without a running process. |

Entries using `on` support existing local jobs only. They cannot run controls,
display logs, check TCP or use the top-level `adapter` and `unit` fields.
The macOS checks read job metadata and executable names without arguments or
environment variables. A passing check cannot establish index freshness,
clipboard behavior, account access or endpoint readiness.

Keep the previous manifest until every consuming CLI understands version 2.
To roll back, restore the previous manifest before selecting an older binary.

## Check a desktop over SSH

Run `setup services --json check` on the machine you want to inspect. The
Linux check asks the current user's systemd manager whether a graphical session
is active. An SSH shell can lack `DISPLAY` even while the desktop is running.

| Running check for a desktop service | State | Check |
| --- | --- | --- |
| No desktop, cleanly stopped until login | `pending-gui` | `untested` |
| Desktop active, service stopped | `inactive` | `failed` |
| Service crashed | `failed` | `failed` |
| Session status missing or in transition | `unknown` | `unavailable` |
| Service running with a live main PID | `running` | `passed` |

Only enabled, loaded user services with a successful stop and no remaining
main process can wait for login. Both `PartOf` and `WantedBy` must name
`graphical-session.target`, with only `tray.target` allowed alongside it.
`RequiredBy` must be empty. Every target that starts the service must be
inactive. System services, background workers wanted by `default.target` and
manager-only checks keep their usual requirements.

For example, a running remote terminal and a desktop panel waiting for login
can pass the aggregate check together. Checking that panel by ID still exits
unsuccessfully. Sign in graphically and repeat the check to verify the panel.

## Existing adapters and controls

Versions 1 and 2 also support the original entries.

```json
{"schemaVersion":1,"services":[
  {"id":"sample","name":"Sample worker","kind":"user","state":"existing",
   "next":"Inspect the journal if the worker fails.","adapter":"systemd",
   "unit":"sample.service","health":{"tcp":"127.0.0.1:8000"}},
  {"id":"future","name":"Future deployment","kind":"infrastructure",
   "state":"planned","next":"Review the deployment plan."}
]}
```

`kind` is `user`, `system` or `infrastructure`. Inventory `state` is `existing`,
`planned` or `unmanaged`. Only existing local user or system entries may
specify an `adapter` and `unit` together. The `systemd` adapter reads
[systemctl's machine-readable show](https://www.freedesktop.org/software/systemd/man/latest/systemctl.html).
The original `launchd` adapter reports unknown state even when a job exists,
because Apple does not provide a stable machine-readable `print` format.
A mismatched platform or inaccessible manager reports unavailable. An
existing entry without an adapter or `on` has unknown local state.

`setup services check [id]` runs the explicitly configured check. A TCP check
connects to a numeric IP and port with a two-second timeout. A remote address
contacts that endpoint. This measures TCP reachability only. Alternatively,
`{"manager":true}` checks registration. The launchd `print` command must
succeed or systemd must report `LoadState=loaded`. Specify at most one check.

`setup services logs ID` displays up to 100 local entries with
[journalctl's unit filter](https://www.freedesktop.org/software/systemd/man/latest/journalctl.html).
For launchd, specify `log_subsystem` to display the last hour of matching macOS
unified logs. A subsystem can differ from the service label. An empty result
does not rule out other logs. Logs may contain sensitive data.

`setup services start|stop|restart ID` prompts for the literal `yes` or accepts
an explicit `--yes`. Controls require `"manage":true` on a local adapter.
These operations run with the invoking user's permissions. They never elevate
or install software. A launchd stop sends SIGTERM and service policy may
restart it. Use the native manager to change that policy.

## Read a report

`setup services --json` emits an array of rows with `id`, `name`, `kind`,
`state`, `check` and `next` strings. The report omits process IDs, paths and
unit labels. `next` is operator guidance. Checks report `passed`, `failed`,
`unknown` for a missing check, `unavailable` for missing evidence, or
`untested` for skipped checks. A targeted check exits successfully only
when it passes. The aggregate check requires a passing result for at least
one existing service and every other existing service due to run now.
`pending-gui`, planned and unmanaged entries remain untested.

## A desktop on demand

The desktop profile provides `agent-desktop` on Linux and
`agent-desktop-view` on macOS and Linux. The Linux command starts a
temporary user service only when requested. It needs a running systemd user
manager. A host with user lingering can run it at the greeter. Keep SSH,
remote agents, monitoring and authentication independent of the compositor.

```sh
ssh example 'agent-desktop start review --demo'
agent-desktop-view example review
ssh example 'agent-desktop status review'
ssh example 'agent-desktop stop review'
```

Close or save the session's applications before stopping it. The temporary
home is discarded. Viewing is passive by default. Request `--control` to
send keyboard and pointer input. Existing computer-use clients need to
target that session explicitly. A new display separates windows and
clipboard surfaces, while processes still share the Unix user's file and
network permissions. For untrusted code, choose a separate account or VM.
