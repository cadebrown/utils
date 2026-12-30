# setup

Inspect a workstation in one terminal, even before installing Nix. The same
binary reads an optional package inventory and can explicitly merge selected
agent settings. Agent inspection is read-only. The exceptions are an explicit settings merge,
an event hook with recording or notifications enabled, and delegation with
`--run`, which invokes a separate client using the client's own permissions.

## Run from a checkout

Use current stable Rust and Cargo from the workspace root.

```sh
cargo build --locked -p setup
target/debug/setup --help
target/debug/setup status
target/debug/setup tui
```

The executable runs independently of the checkout. Cargo may download crates
during the build. Local inspection needs no network service, login, account, Git
metadata or package manager. For a local check after dependencies are cached,
run `cargo test --offline --locked -p setup` and
`cargo clippy --locked --all-targets -- -D warnings`.

| Command | Result |
| --- | --- |
| `setup status [--json]` | Hardware, uptime, load averages, system profile and inventory evidence |
| `setup motd` | Seven lines for an interactive shell, with width-aware meters and abbreviated source revision |
| `setup tui` | A live CPU chart and selected package list. Press Tab to switch, arrows or j/k to scroll, Home or End to jump, q or Esc to leave. |
| `setup tools [filter] [--versions] [--json]` | Selected package names in inventory order. Match a case-insensitive substring. An empty match succeeds. |
| `setup tools --groups [filter]` | List catalog groups, package counts and external requirements. |
| `setup tools --group NAME [filter]` | Inspect one group and its packages. |
| `setup tools --commands [filter]` | Find executable names and their owning packages. |
| `setup tools --docs [filter]` | Find documentation paths, generated guides and upstream sites. |
| `setup integrations`, `setup login`, `setup auth` | [Connect accounts and verify identities](../../docs/integrations.md) |
| `setup github` | [Use an opt-in GitHub App](../../integrations/github/README.md) |
| `setup services` | [Inspect selected services](../../docs/services.md) |
| `setup doctor` | Check for usable measurements, a readable inventory, future timestamps and a mismatched running system where comparable. |
| `setup completions fish` | Write a completion script to stdout. Bash and Zsh use `bash` and `zsh`. |
| `setup agents list [section] [--find query] [--from file]` | [Search a versioned, declared profile](../../docs/agents.md) |
| `setup agents doctor` and `plugins` | [Check executable resolution, settings and plugin identifiers](../../harnesses/README.md) |
| `setup agents skills` | [Inspect skill ownership and aliases](../../agents/ownership.md) |
| `setup agents connections` | [Compare generated server selections with local settings](../../agents/connections.md) |
| `setup agents event` and `usage` | [Handle a completion and read aggregate counts](../../agents/events.md) |
| `setup agents delegate` | [Preview a task before sending it to another client](../../agents/delegate.md) |
| `setup agents eval` | [Check a saved answer against a case without sending it](../../agents/evals/README.md) |
| `setup agents diff` | [Preview agent setting changes and conflicts](merge.md) |
| `setup agents apply` | [Apply the reviewed merge](merge.md) |

For a login banner, invoke `setup motd` only from an interactive shell with
terminal output. Leave automated commands and file transfers alone. Both
`status` and `motd` suppress ANSI styles when piped, when `NO_COLOR` is set
or when `TERM=dumb`. The TUI requires interactive stdin and stdout.

## Tool catalog

Catalog modes read `$XDG_CONFIG_HOME/setup/environment/catalog.json` (or
`$HOME/.config/setup/environment/catalog.json`), independently of the legacy
inventory. Use `--from FILE` to select another catalog, and `--json` for
structured output. Combine `--group NAME` with `--commands` or `--docs` to
restrict results. Filters are case-insensitive. Quote multiple words, as in
`setup tools --commands "native compiler"`. Each word can match a command,
package, description or group. Group names are case-insensitive. Documentation
paths and URLs are listed without opening them or accessing the network. Missing
documentation is simply omitted. Catalog files may be symlinks to regular files
and are limited to 8 MiB. Invalid catalogs and unknown groups are errors.

Exact command or package names appear first in command and documentation
results. Other matches remain visible. Catalog filters search names,
descriptions and groups. Use a text search for document contents. JSON
package rows include their `commands` and `groups` arrays.

For example, this searches ripgrep's installed references from Bash or Zsh.

```sh
setup tools --docs ripgrep --json |
  jq -rj '.docs[] | select(.name == "ripgrep") | .docs[] | ., "\u0000"' |
  xargs -0 -r rg -z -n -m 3 -- 'line number'
```

Inspect catalog paths before searching an unfamiliar catalog. This searches
readable files under the reported paths. Compressed manuals and formats not
readable as text may need their own viewer. `rg` reports unreadable paths and
returns no matches when the text is absent.

## Measurements

Load averages cover 1, 5 and 15 minutes. They measure workload, not CPU
percent. The TUI calculates CPU utilization between successive samples. It
waits a second for the first reading and keeps at most 120 samples in memory.
Status and login never wait for that second sample. Memory uses the operating
system's used and total figures. Disk usage is root filesystem capacity less
space available to the current user, including unavailable or reserved space.
On APFS, other volumes sharing the container can also consume this capacity.

The selected generation comes from the target name of
`/nix/var/nix/profiles/system` when it matches `system-N-link`. A separate
comparison resolves that profile and `/run/current-system`. A match establishes
that the two links point at the same store path. It says nothing about user
files, other profiles or whether a service has restarted.

## Inventory and JSON

Read `$XDG_CONFIG_HOME/setup/inventory.json` when the base directory is
absolute, otherwise `$HOME/.config/setup/inventory.json`. The optional file
must resolve to a regular file no larger than 1 MiB. A minimal example is

```json
{
  "host": "demo",
  "revision": "a1b2c3d",
  "tools": ["fish", "git"],
  "capabilities": ["shell"]
}
```

Optional fields are `versions` (package name to version string), `external`
(an array of prerequisites managed separately) and `sourceTimestamp` (Unix
seconds). The package list describes a selection. It does not establish which
executables are installed or what is on PATH. Source age measures elapsed time
since the supplied timestamp. It cannot establish activation time, upstream
freshness or configuration drift. Use a local, nonsecret inventory. Review
hostnames and package details before sharing a report.

Both JSON commands return objects with integer `schemaVersion` equal to 1.
Consumers should tolerate extra fields.

- `tools` returns `tools`, an array of strings. With `--versions` it also
  returns `versions` keyed by the matched names, with null for missing entries.
- `status` returns CLI `version`, observed `hostname`, `os`, `architecture`,
  `cpu`, `logicalCpus`, `uptimeSeconds`, three numbers in `load`, and
  `memory` and `disk` objects with `usedBytes` and `totalBytes`. Hostname, OS,
  CPU brand and disk may be null when unavailable.
- The same report contains nullable `generation`, `runningMatchesProfile`,
  `sourceAgeSeconds`, `inventory` and `inventoryError`. A missing inventory
  leaves the last two null. Invalid inventory produces an error description
  and hardware remains available. A future timestamp yields null age.

Exit 0 means the command produced its result. Exit 1 means a doctor finding
or a merge conflict. Exit 2 means invalid arguments. Exit 3 means the command
could not run, for example because `tools` needs a valid inventory or `tui`
needs a terminal. Diagnose inventory errors by checking the generated JSON
and correcting its source. The CLI never repairs the profile on its own.

## Keyboard reference and candidate settings

Run `setup keys` for the supplied desktop catalog. `setup keys Shift+7` finds matching chords, and `setup keys --platform macos` limits the results to one OS. `--json` returns schema version 1. No matches produce exit 1 and an empty list in JSON mode. `setup keys --html > keys.html` exports the whole catalog with offline filters. Use `--from ~/.config/setup/keys.json` for a rendered profile. Profiles describe intent and do not observe the running window manager.

Use `setup agents diff --from DIR` to preview a candidate directory before adoption. The [settings guide](merge.md) explains the baseline, conflicts and recovery.
