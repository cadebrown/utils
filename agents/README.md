# One working agreement across agent clients

Use [common.md](common.md) on its own as a starting point for user instructions, and copy individual [skills](skills/) into a client’s skill directory if desired. The Nix module assembles the agreement, local commit policy, role descriptions and client guidance into complete files. It also renders the [role definitions](roles.nix) in each supported format. Local inspection runs only when requested. The optional completion hook provides daily counts and local alerts.

## Preview

Each client receives the CLI preference and examples filtered by the selected packages. The [tool-routing skill](skills/tool-routing/SKILL.md) compares command coverage with hosted tools. For example, check `setup tools --commands gwscli` before requesting another Workspace connection. The active client still determines tool access, and this guidance never registers or starts servers.

From the repository root, inspect a synthetic selection without installing packages or writing into your home directory.

```sh
nix eval --impure --json --expr '
  (import ./agents {
    pkgs = {};
    packageNames = [];
    tools = [ "git" "ripgrep" "uv" ];
  }).files
' | jq -r '.[".codex/AGENTS.md"], .[".config/agents/environment.md"]'
```

For integration, pass the consumer’s Nixpkgs set as `pkgs`. The result has a list of derivations in `packages` and a map from home-relative paths to text in `files`. The default package list is `[ "codex" "opencode" "pi-coding-agent" ]`. Replace `packageNames` to select a different set or supply `[]` to use existing installations. The optional `claude-code` and `grok-build` packages require an appropriate platform and an explicit unfree package policy in the consumer. Package selection is independent of file generation. A consumer can select a subset of the paths.

- Leave `trusted` at its default of `false` to require a specific commit request. Set it to `true` to allow a focused local commit after an authorized implementation passes its checks, subject to project rules. The guidance still requires explicit authorization for pushes, external writes, activation and destructive changes. The switch does not change a client’s approval mode or sandbox.
- Pass `tools` as a list of public package identifiers. The module sorts and deduplicates it in `~/.config/agents/environment.md`. Supply no secrets or private inventory. Generated content can enter the Nix store and the model’s context.
- Use `opencodeMajor = 1;` for OpenCode 1.x. The default targets 2.x. The two clients use different permission keys. Verify the installed major version before adopting files independently of the package set.

## What a client sees

| Client | Instructions under home | Role support |
| --- | --- | --- |
| [Codex](https://developers.openai.com/codex/subagents/) | `.codex/AGENTS.md` | Standalone TOML in `.codex/agents/`. The supplied explorer and worker specialize built-in roles. |
| [Claude Code](https://code.claude.com/docs/en/sub-agents) | `.claude/CLAUDE.md` | Markdown in `.claude/agents/` with tool lists for inspection roles |
| [Cursor](https://cursor.com/docs/context/subagents) | `.cursor/rules/working-agreement.mdc` | Markdown in `.cursor/agents/`. User-level rules and roles depend on the editor or CLI version and execution location. |
| [OpenCode](https://opencode.ai/docs/agents/) | `.config/opencode/AGENTS.md` | Markdown in `.config/opencode/agents/` with explicit restrictions for inspection roles |
| [Pi](https://github.com/earendil-works/pi/blob/main/packages/coding-agent/docs/configuration.md) | `.pi/agent/AGENTS.md` | Works directly without requiring a delegation extension |

The twelve roles share instructions across four clients. By default only the worker delegates to another role, and inspection roles receive narrower tool settings. A trusted profile can select `options.agents.nativeDelegation = true;`. The client then controls nesting and tool availability. Roles inherit the session’s access and model. Inspection remains an instruction, so request a client-enforced read-only session for stronger isolation. The client's native limits and organization policies still apply.

The explorer, extractor, researcher, reviewer, design-critic and infra-scout inspect evidence. Supply the diff or relevant paths if shell use is unavailable. The coder and patcher implement assigned changes. The verifier and nix-doctor may need to run checks that write temporary outputs. The ui-operator follows an agreed interaction path and stops at consequential actions. The default is to inherit the model. Codex roles can override the model and effort with `roleSettings`. Role descriptions alone cannot enforce isolation. Check effective permissions and connected tools on the actual client before delegating sensitive work.

The [authored skills](skill-coverage.md) have a single source each. The default profile renders them under both `.agents/skills/` and [`.claude/skills/`](https://code.claude.com/docs/en/skills). Clients that [search both locations](https://opencode.ai/docs/skills/) can discover the same skill twice. Keep the copies identical. If the directories are already linked together, select only one destination. The profile assumes default user directories. Check custom home variables and instruction overrides before rollout.

## Inspect a profile

- [Client routes](adapters.md) cover 15 registry entries including editor and terminal variants. Check project templates before copying them. Each client can have different native discovery and approval behavior.
- [Inspect installed clients](../harnesses/README.md) with `setup agents doctor` and `setup agents plugins`. Compare this with the generated selection using `setup agents list`. Add `--from catalog.json` to check a candidate. Use `--find` or pass a section such as `roles`, `skills` or `languages`.
- Run the [skill audit](ownership.md) before installing an [upstream skill](upstream/README.md). The general and Claude directories can point to one location. Select `skillRoots = [ ".claude" ];` in that case. Select a different root on an independent machine. The five capability-specific workflows follow the profile's roots along with their helper files.
- [Language integrations](../development/agents.md) include an optional local Claude plugin and an OpenCode 1 preview. Check for competing servers. [Optional vendor clients](../harnesses/packages/README.md) require separate review.
- [Preview a delegation](delegate.md) without dispatch, or use a [recorded evaluation](evals/README.md) to check an answer offline. [Completion hooks](events.md) provide local counts independent of the [session index](../integrations/README.md#search-previous-conversations).

```nix
{
  options.agents = {
    excludedSkills = [ "lean" ];
    upstreamSkills = [ "uv" "ruff" ];
    roleSettings.coder = { effort = "high"; servers = []; };
    events = { record = true; notify = false; };
  };
}
```

This example generates a hook preview. It leaves executable client configuration unchanged. The Codex role restriction disables the selected profile's known servers. Additional servers configured independently remain under client control.

## Preferences and MCP

The [workstation policy](workstation.nix) separates personal model, fallback and desktop selections from shared behavior. Only explicitly selected trusted profiles request high concurrency and broad tools. The [plugin policy](../harnesses/README.md#rebuild-a-plugin-selection) records source and intended ownership. Use `harness-inspect --plugin-plan` to compare its declarations with local evidence. [Client settings](power-clients.md) explain the OpenCode v2 gate, Pi defaults and the distinction between concurrency, depth and a web search budget.

The `preferences` and `servers` inputs produce previews under `~/.config/setup/desired/`. They never read live settings. Use only nonsecret inputs. Environment variable references are resolved by the client, outside Nix.

```nix
{
  preferences = {
    codex.model_reasoning_effort = "high";
    claude.env.EXAMPLE_FEATURE = "on";
  };
  servers = {
    docs = { url = "https://docs.example.org/mcp"; bearerTokenEnvVar = "DOCS_TOKEN"; };
    index = { command = "sample-index"; args = [ "--stdio" ]; envVars = [ "INDEX_DIR" ]; };
  };
}
```

| Preview | Intended use |
| --- | --- |
| `codex.toml` | Review and merge into `~/.codex/config.toml`, including [MCP tables](https://developers.openai.com/codex/mcp/). |
| `claude.json` | Review and merge into `~/.claude/settings.json`. |
| `pi.json` | Review the Bash path, optional [built-in theme](https://github.com/earendil-works/pi/blob/main/packages/coding-agent/docs/themes.md), provider and model, thinking level, terminal progress and project trust for `~/.pi/agent/settings.json`. Choose `system` to follow the terminal palette, or `light` or `dark` for a fixed theme. |
| `claude-mcp.json` | Inspect or load explicitly with `claude --mcp-config ~/.config/setup/desired/claude-mcp.json` in a trusted workspace. This is a [separate connection document](https://code.claude.com/docs/en/mcp), never a replacement for `~/.claude.json`. |

By default the previews set Codex’s [`agents.max_depth`](https://developers.openai.com/codex/config-schema.json) to 2 and Claude’s [`CLAUDE_CODE_MAX_SUBAGENT_SPAWN_DEPTH`](https://code.claude.com/docs/en/sub-agents) to the string `"2"`. Override those fields in the corresponding preferences. Review unsupported client keys against the installed version. Codex preferences support nested tables, arrays, strings, numbers and booleans. The registry exclusively owns `codex.mcp_servers` and Claude’s separate `mcpServers` document.

Pi provider and model must be selected together. A provider change can move requests away from a local provider; review the destination, authentication and data handling before applying it. `defaultProjectTrust` accepts `ask`, `never` or `always`; `always` requires `trusted = true`. Pi's trust decision can be affected by saved decisions and extensions. When the fallback is `always`, protected project resources may load automatically, including executable extensions. Review [Pi project trust](https://github.com/earendil-works/pi/blob/main/packages/coding-agent/docs/security.md) before applying this preview. Unselected Pi options are omitted.

Each server name uses letters, digits, hyphens or underscores. Choose one transport per entry. A local command can have a list of arguments and environment variable names. A remote URL can reference a bearer token by variable name. The renderer accepts HTTPS and loopback HTTP URLs without embedded credentials, query strings or fragments. Keep secrets out of commands and arguments. Verify referenced variables are available without printing their values. Review the executable and endpoint before activation, since loading the configuration can start programs and contact servers. The default registry is empty. The [optional service directory](../integrations/agent-services.nix) pairs local servers with their packages. Check [connection conflicts](connections.md) before loading any preview.

## Adoption and recovery

Review a diff of every destination, including symlinks and existing role names. Use a file manager that rejects unmanaged collisions and preserves the previous generation. Keep only one owner for each file. To check drift, compare the rendered content with the managed files and inspect the client’s resolved configuration in a new session. An unchanged render should require no writes. Restore the prior generation to roll back and restart the client. Login state, project trust, credentials, provider settings, plugins and mutable client configuration remain application-owned.

Run `python3 agents/test.py` with Python 3.11+ and Nix. The test checks both trust policies, valid and rejected inputs, repeatable output, all expected paths and role formats. The optional `--clients` probe uses a disposable home and the installed executables. It inspects discovery without submitting a model task.

Run the discovery probe with installed Codex CLI, Claude Code, OpenCode 1 and Pi in a disposable home. It checks Codex prompt assembly, Claude’s initialization catalog, recognition of both MCP transports in both clients, OpenCode’s reviewer permissions and skills, and Pi’s skill commands. The separate route tests cover structurally valid Grok settings and OpenCode. OpenCode 2 has structural checks only. The MCP probes use a synthetic command and a loopback address. They check parsing and discovery only. No test establishes end-to-end role performance, server connectivity, online authentication or policy enforcement.

## Updating mutable preferences

The Rust CLI implements a [three-way merge](../tools/setup/merge.md) for selected settings. Review `setup agents diff` before an explicitly authorized apply. It never changes the system profile and does not sign in to a provider. Generated instructions express user intent. Enforcement, model access and concurrency limits are client and account capabilities.

## Claude Code status line

`setup agents statusline` formats the [Claude Code status line event](https://code.claude.com/docs/en/statusline) from standard input. Configure `statusLine` in Claude's settings with `{"type":"command","command":"setup agents statusline"}` after reviewing the settings change. It displays the model, current directory name, context use when available, and supplied session duration, cost, agent name and worktree branch. A branch is shown only when Claude supplies `worktree.branch`; the command does not run Git. It reads at most 64 KiB, uses no network or transcript, and strips control characters from event labels. Missing fields are omitted; malformed or oversized input returns an error.
