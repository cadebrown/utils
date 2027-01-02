# Merge selected agent settings

Use this when an application and your setup both edit the same settings file. Keep the live file writable. Supply only the fields you want to manage in a separate desired file. Never put credentials, login state or secrets in desired files. A package manager may make those inputs publicly readable on the machine.

| Client | Desired input | Writable file |
| --- | --- | --- |
| Codex | `~/.config/setup/desired/codex.toml` | `~/.codex/config.toml` |
| Codex Stop hook | `~/.config/setup/desired/codex-hooks.json` | `~/.codex/hooks.json` |
| Devin update setting | `~/.config/setup/desired/devin-settings.json` | `~/.config/devin/config.json` |
| Pi shell | `~/.config/setup/desired/pi.json` | `~/.pi/agent/settings.json` |
| Claude Code | `~/.config/setup/desired/claude.json` | `~/.claude/settings.json` |
| Gemini CLI | `~/.config/setup/desired/gemini-settings.json` | `~/.gemini/settings.json` |
| Kimi Code | `~/.config/setup/desired/kimi-settings.toml` | `~/.kimi-code/config.toml` |
| Kimi TUI | `~/.config/setup/desired/kimi-tui-settings.toml` | `~/.kimi-code/tui.toml` |
| GitHub Copilot CLI | `~/.config/setup/desired/copilot-settings.json` | `~/.copilot/settings.json` |
| Antigravity CLI | `~/.config/setup/desired/antigravity-cli-settings.json` | `~/.gemini/antigravity-cli/settings.json` |
| Grok Build | `~/.config/setup/desired/grok-settings.toml` | `~/.grok/config.toml` |
| OpenCode v2 settings | `~/.config/setup/desired/opencode-settings.json` | `~/.config/opencode/opencode.json` |

OpenCode v2 settings merge three-way into `~/.config/opencode/opencode.json` only when the selected package supplies `opencode-major.json` with `2` and no alternate `opencode.jsonc` exists; otherwise the fragment is preview-only and apply reports it skipped. V1 and v2 can use the same global path, so the input alone cannot establish a safe target. A settings fragment must keep `update = "disable"` and must not carry `mcp`, `provider` or `providers` sections — server entries and provider credentials are connection records, not settings — and must pass shape checks for permissions, compaction, agents and plugins. Violating fragments are rejected before any write, including when preview-only. When the fragment lists `plugins` remove directives (such as disabling OpenCode's context-cap plugins), they merge additively: pre-existing and locally added entries stay, previously managed directives removed from the fragment are removed, and local edits never cause a cross-client merge conflict. If OpenCode is preview-only and the only input, apply returns an error; other selected clients can still be applied.

Grok Build v2 uses the terminal profile in `~/.grok`. A stale `cursor-cli-settings.json` file cannot change `~/.cursor/cli-config.json`. The editor still owns its `.cursor` settings and plugins. No terminal settings or credentials are moved between profiles.

Copilot 1.0.129 stores user settings in `settings.json`; `config.json` is application state and is not a merge target. Copilot also supports JSONC: this merger rejects comments and trailing commas rather than stripping them. See [Copilot's configuration reference](https://docs.github.com/en/copilot/reference/copilot-cli-reference/cli-config-dir-reference), [Kimi's data locations](https://www.kimi.com/code/docs/en/kimi-code-cli/configuration/data-locations.html), [Gemini settings](https://github.com/google-gemini/gemini-cli/blob/main/docs/cli/settings.md), [Antigravity's reference](https://antigravity.google/docs/cli/reference/?app=antigravity), [Grok settings](https://docs.grok.com/build/settings/reference), and [OpenCode configuration](https://opencode.ai/docs/config/).

These paths use `HOME`. Select the files to manage by supplying their desired inputs. A missing input skips that client, including any previous baseline. At least one input is required. The command allows managed symlinks for desired inputs. It rejects symlinks in writable paths below home, including the local baselines.

## Try it in a disposable home

From the repository root, run the following in a POSIX shell. The commands use the local debug binary. No client installation or network connection is needed to run it.

```sh
cargo build --locked -p setup
demo=$(mktemp -d)
mkdir -p "$demo/.config/setup/desired" "$demo/.claude"
printf '%s\n' '{"language":"english"}' > "$demo/.claude/settings.json"
printf '%s\n' '{"theme":"dark"}' > "$demo/.config/setup/desired/claude.json"
printf '%s\n' 'model_reasoning_effort = "high"' > "$demo/.config/setup/desired/codex.toml"
HOME="$demo" ./target/debug/setup agents diff
HOME="$demo" ./target/debug/setup agents apply
HOME="$demo" ./target/debug/setup agents diff
cat "$demo/.claude/settings.json"
```

The first preview lists the fields to set and baselines to record. The second reports unchanged files. Claude retains its original language alongside the new theme.

## Read the preview

`setup agents diff --from DIR` previews the selected agent files in `DIR` before activation. It compares them against the live settings and accepted baselines under the current `HOME`; it does not copy or change those files. One missing candidate skips that client, and an empty selection is an error. The directory input is available only to `diff`; `apply` always uses the configured desired inputs.

`setup agents diff` only reads files. `setup agents apply` computes a fresh plan, checks inputs again and writes it explicitly. Neither command runs at login. Reports show actions and field names, never setting values. Complex key names such as project paths appear as `<key>`. Treat the output as private because simple key names may still identify local settings.

Each client has its own last accepted **desired** file in `~/.local/state/setup/agents/`, using the same filename as its input. This baseline excludes unrelated live preferences. The merger compares TOML tables and JSON objects field by field. Arrays are indivisible, including lists of objects. JSON null is a value.

| Compared with the baseline | Result |
| --- | --- |
| Only the desired field changed | Set or remove the field. |
| Only the live field changed or disappeared | Keep the local edit and report it. |
| Both versions agree | Keep the field and accept the new baseline. |
| Both changed differently | Report a conflict and block the whole apply. |

On first use an existing field that differs from the desired value conflicts. Unselected fields stay untouched. To withdraw a managed field, omit it from a **present** input. An empty TOML file or JSON `{}` withdraws all previously managed fields for that client. Removing a table preserves application-added children. A local change to a field being withdrawn conflicts.

Exit code 0 means a clean plan or successful apply, 1 means conflicts and 3 means an input or I/O failure. Invalid TOML, duplicate JSON keys, non-object JSON roots and files larger than 4 MiB are rejected. This checks file structure, not which options a particular client version supports.

## Resolve conflicts and recover

Close clients that may be saving preferences. To keep a local edit, put that value in the desired input. To accept the proposed value, edit the live field to match it. Use the same approach for deletions. Preview again and apply to record agreement. To roll back, restore the previous desired files, preview and apply. Keep private copies of the original live files and baselines if you need byte-for-byte restoration.

Changed files use same-directory atomic replacement with mode `0600`. New directories use `0700`. Reapplying an unchanged plan leaves file contents and timestamps alone. JSON is pretty-printed on change. TOML edits preserve surrounding syntax where possible. Comments attached to removed fields may disappear.

The command plans all selected applicable clients before writing. It rechecks snapshots and verifies each target before recording its baseline. There is no multi-file transaction or lock on external editors. A concurrent save can still race a rename. After an interruption or I/O error, inspect the clients and run the preview again. A completed target write that already matches the desired values can be adopted on retry.


MCP credential and environment fields can depend on the exact endpoint or program. If a local
server definition has diverged, a changed transport, URL, command, argument list or working
directory requires review as a unit. A deleted server with local fields also blocks the merge.
The merge does not follow custom client home overrides. Verify the selected user locations before
applying. See [completion hooks](../../agents/events.md) for the separate Codex trust step.
