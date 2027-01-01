# Optional agent client preferences

`power-clients.nix` returns settings previews and session variables that turn off supported client updaters. The `trusted` argument defaults to false; setting it to true adds broad approval preferences for a personal trusted profile.
These are candidate user-level preferences for a trusted personal environment,
not complete config files. Review and merge only selected keys into the actual
app config, preserving credentials, existing keys, and managed policies. Do not
use a broad approval mode for untrusted work. The module does not establish
workspace trust, install files, launch clients, or change models. Keep a backup
before any merge; restore it to undo the change.

| Client | Preview | Intended location and limitations |
| --- | --- | --- |
| OpenCode v2 | `opencode-settings.json` | Only `update = "disable"` is eligible for the normal three-way merge. The selected package must supply the v2 marker and there must be no alternate `opencode.jsonc`. Missing or other major versions and JSONC remain preview-only. Duplicate JSON keys, unreadable files, competing changes or extra requested fields require review. Unrelated local configuration and server entries are preserved. V2's default build policy already allows most operations; its sensitive-file prompts and other policies remain in force. This does not assert workspace trust. [Config](https://opencode.ai/docs/config/), [permissions](https://opencode.ai/docs/permissions/). |
| Gemini CLI | `gemini-settings.json` | `~/.gemini/settings.json`: disables updates; with `trusted = true`, auto-approves edits. Full tool approval is a session-only `--approval-mode=yolo`; it is deliberately not enabled globally. [Settings](https://github.com/google-gemini/gemini-cli/blob/main/docs/cli/settings.md), [CLI](https://github.com/google-gemini/gemini-cli/blob/main/docs/cli/cli-reference.md). |
| Kimi Code | `kimi-settings.toml`, `kimi-tui-settings.toml` | Merge into `~/.kimi-code/config.toml` and `tui.toml` respectively. With `trusted = true`, auto mode makes decisions without prompts. Thinking is enabled with high effort where supported, telemetry is off, and update installation is disabled. The trusted profile sets no time limit for background shell tasks or subagents, so a stuck task must be stopped manually. Managed policy takes precedence. [Configuration](https://www.kimi.com/code/docs/en/kimi-code-cli/configuration/config-files.html), [locations](https://www.kimi.com/code/docs/en/kimi-code-cli/configuration/data-locations.html). |
| Devin CLI | `devin-settings.json` | Existing integration targets `~/.config/devin/config.json`; this retains its `auto_update = false` fragment. The pinned CLI describes `permission_mode` in its config and `dangerous` auto-approves all tools. The candidate sets it only for `trusted = true`; workspace trust remains independent. [CLI](https://docs.devin.ai/work-with-devin/devin-cli). |
| Copilot CLI | `copilot-settings.json` | Merge into `~/.copilot/settings.json`: no auto-update and high effort when supported. With `trusted = true`, broad interactive permissions are also selected. This does not select trusted folders; managed restrictions and deny rules still apply. Broad permission permits shell, file and network operations within the client's authority. [Configuration](https://docs.github.com/en/copilot/reference/copilot-cli-reference/cli-config-dir-reference), [trust](https://docs.github.com/en/copilot/how-tos/copilot-cli/set-up-copilot-cli/configure-copilot-cli). |
| Grok Build legacy CLI | `cursor-cli-settings.json` when trusted | Review `approvalMode = "unrestricted"`, notifications, default exploration model and `autoAcceptWebSearch = false` in `~/.cursor/cli-config.json`. The last three entries are client-observed preferences. Confirm them in the selected release before adoption. This grants broad tool approval. Do not use `--force` or `--yolo`, which also approve workspace trust. [Cursor changelog](https://cursor.com/changelog/cli-feb-18-2026). |
| Antigravity CLI | `antigravity-cli-settings.json` when trusted | Merge into `~/.gemini/antigravity-cli/settings.json`: `always-proceed` permits commands, web requests and MCP calls except explicit ask/deny rules. [Reference](https://antigravity.google/docs/cli/reference/?app=antigravity). |
| Grok Build terminal | `grok-settings.toml` | Review `~/.grok/config.toml`. Disable launch-time update checks. The trusted profile selects `ui.permission_mode = "always-approve"`. [Settings reference](https://docs.grok.com/build/settings/reference). |

Fragments are independent of personal and employer inputs. These settings are
not a sandbox; agents still execute with the user's authority. A default mode
is global to that client, not conditional on the current directory. If a client
does not enforce a separate workspace trust gate, use a separate profile or
session-scoped option for trusted projects instead of installing broad defaults.
Upstream documentation can move independently of pinned package versions;
verify each field against the selected version before adoption.

### Startup and long sessions

With the preferences module selected, `PI_OFFLINE=1` suppresses Pi's startup version and model catalog refresh. It still sends inference requests to a selected provider. Review new catalogs together with the pinned package. See the [Pi environment reference](https://github.com/earendil-works/pi/blob/v1.12.0/packages/coding-agent/docs/environment-variables.md).

For a trusted environment, [Gemini CLI 0.47](https://github.com/google-gemini/gemini-cli/blob/v0.47.0/docs/reference/configuration.md) keeps folder trust on, enables terminal notifications, uses a 90% compression threshold, leaves the turn count unlimited and allows 900 seconds of shell inactivity. The Antigravity CLI preview also requests notifications for completion or required input. These are native client signals. The local activity counter only includes explicit event hooks. See [delegation](delegate.md) for the separate flags used on trusted launches.


### Delegation and long searches

In a trusted profile, `agentOptions.claudeWebSearchLimit` defaults to 1,024 calls. It must be a positive integer. This is a per-session ceiling, independent of concurrency, billing limits and available memory. [Claude Code’s environment reference](https://code.claude.com/docs/en/env-vars) documents that the old `CLAUDE_CODE_MAX_SUBAGENTS_PER_SESSION` became a no-op in 2.1.224. It still supports separate depth, concurrency and `CLAUDE_CODE_MAX_WEB_SEARCHES_PER_SESSION` controls. An existing local web search limit can block adoption. Keep that value explicitly in the consumer or reconcile it after a reviewed backup.

A caller may select `agentOptions.claudeFallbackModels` for provider overload. The unconfigured default supplies no fallback. The trusted profile requests automatic teammate placement. See [Claude Code settings](https://code.claude.com/docs/en/settings-reference). The [Pi preferences](https://github.com/earendil-works/pi/blob/v1.12.0/packages/coding-agent/docs/settings.md) retain visible thinking blocks, quiet startup, condensed changelogs, compaction with 16,384 reserved and 20,000 recent tokens, and three retries starting at two seconds. These are user defaults. Project choices and provider limits can take precedence.
