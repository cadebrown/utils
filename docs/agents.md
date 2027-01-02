# Review an agent profile

A missing skill can mean that the profile never selected it, the file is absent, or the client did not load it. Check those questions in order. The first two can be answered without starting a model.

## Test a decision

Give the agent a case where the first successful fix has a cost. For example, clearing a cache restores one report after its source changes, but rebuilding it on every read slows all reports. A useful answer restores the report, checks how the cache detects changes and tests a second report against both changed and unchanged input. If the cache already supports versioned keys, try that before adding a new setting. A passing configuration check alone cannot establish that the agent will make this choice.

## Try a small selection

Run this from the public repository with Rust and flake-enabled Nix. The fixture uses no account and writes only into a new temporary directory.

```sh
demo=$(mktemp -d)
nix eval --impure --raw --expr '
  (import ./agents {
    pkgs = {};
    packageNames = [];
    tools = [ "git" "uv" ];
    servers.guide.url = "https://example.org/mcp";
  }).files.".config/agents/catalog.json"
' > "$demo/catalog.json"
just agents list skills --find handoff --from "$demo/catalog.json"
just agents list roles --find reviewer --from "$demo/catalog.json"
just agents doctor --home "$demo"
```

Expect the handoff skill and reviewer role. The inspector uses the real command search path and the temporary home. It cannot establish that a tool is signed in or that a plugin is running. A warning about multiple commands means shells may resolve different installations.

## Set Codex worker capacity and idle delay

A session can need many workers for a short burst. In a full workstation profile, set the worker limit and the unload delay independently.

```nix
agentOptions = {
  codexMaxConcurrentThreadsPerSession = 48;
  codexThreadUnloadDelaySecs = 90;
};
```

The first option sets `agents.max_concurrent_threads_per_session` to a positive integer. By default, trusted profiles select 1,024 and other profiles leave the choice to Codex. The second sets `thread_unload_delay_secs` at the root of `config.toml`. Omit it to use the client default, or set it to zero for immediate unloading once eligible.

[Codex starts the timer](https://developers.openai.com/codex/config-reference/) when a thread is idle and its owner has released it. A parent conversation can keep a finished worker and its MCP connections open. The delay cannot force an attached worker to exit. Check the generated TOML with `setup agents diff`. Remove both options to restore the profile defaults.

## What reaches a client

| Stage | Example | Inspect |
| --- | --- | --- |
| Composition | Select a development group, optional skills and servers | `setup agents list languages`, `setup agents list skills` |
| Discovery | One working agreement with guidance for each client | `~/.config/agents/clients.json` and the client's own diagnostics |
| Local state | Different clients can share a skills directory | `setup agents skills`, `setup agents plugins` |
| Connections | A server can be declared but missing or have local credentials | `setup agents connections`, then review the intended destination |
| Preferences | Two edits to the same field require a choice | `setup agents diff` |
| Verification | Check a saved answer against a small set of objective criteria | `setup agents eval view agents/evals/example.json` |

All list commands support `--from` and `--json`. Use `setup agents delegate codex --cwd "$PWD" --read-only` to preview a separate task. Dispatch requires `--run` and a task on standard input. Choose a trusted client and workspace. A reviewer can examine the rubric separately from the solver prompt. Neither an agent's self-assessment nor a passing fixture establishes correctness.

## Shared agent Chrome

The full workstation gives every agent client the same signed-in Chrome through `agent-chrome`. Chrome DevTools MCP and Playwright MCP attach to that browser. See [Shared agent Chrome](agent-chrome.md). Project tests still use an isolated browser. Login and status commands do not start Chrome. Starting an MCP server does. Headless sessions reuse the same profile.

## Keep unwanted changes out

The [profile](profile.md) generates one catalog and the native files required for each selection. The [skills checklist](skills.md) covers provenance and testing. Pinned third-party skill directories may contain scripts. Review those scripts before use. Client-owned settings stay writable. Applying a profile and accepting settings changes are separate operations. Preserve a private backup before either one.

A client might not support a requested credential reference or project instruction. Inspect the route's omissions. Keep the previous installation until the chosen client demonstrably finds the new one. To recover, restore the prior profile and settings and verify the original workflow in a new session.

## Optional local history

With the integrations capability enabled, setting `options.integrations.history.sources = [ "codex" "claude" ];` selects an event-driven Memex watcher for those two local providers. Without a selection there is no service. It starts only on an activated Home Manager configuration. Use `memex index stats --non-interactive` for evidence of ingestion. Use `--content memories` for supported memory notes. An index follows source deletions, so plan backups separately.

[Credential filtering](https://github.com/nicosuave/memex/blob/v0.43.5/docs/configuration.md#secret-redaction) can miss sensitive content. Keep every index private. The optional `setup agents usage` report reads separate daily Stop counts. It never reads the search index and makes no cost or usage-quota estimates.
