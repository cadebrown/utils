# Review and add MCP connections

`setup agents connections` compares the generated client snippets in
`~/.config/setup/desired/` and their routing manifest in
`~/.config/agents/clients.json` with current user settings. It reads local
files only. It does not start a client, resolve environment variables, contact
servers, change files, or establish which profile is actually active.

## Add one missing registration

First inspect the generated entry and the client’s active profile. An open
client may notice a saved file and start the server. Close it before applying
if you want to control when that happens. Setup never launches the client,
contacts the server, authenticates or grants consent.

For example, choose a profile with a `guide` server at
`https://example.org/mcp`. In a disposable home, run these commands one at a
time. The first command only previews the change.

```sh
setup agents connections preview --client cursor --server guide
setup agents connections apply --client cursor --server guide
setup agents connections rollback --client cursor --server guide
```

The expected results are `would-add`, `added`, then `rolled-back`. Reapplying
an identical entry returns `already-present` without adopting or changing it.
Existing entries with different fields, even a disabled flag, stop the
operation. No command can replace a server or apply every server at once.
Verify actual availability in the client separately.

- Each subcommand requires exact client and server IDs. Only comparison and
  preview accept `--home` and `--from`. Apply reads the active home’s generated
  files. Rollback uses the original target and receipt even if the profile changed.
- Supported clients are Cursor, Antigravity, Pi, Gemini CLI, Copilot CLI,
  Devin, Kimi, Zed and OpenCode v2 with nested `mcp.servers`. Cursor and
  Antigravity each share their file with their CLI. Use the default user
  locations and strict JSON. Review project overrides separately.
- Use plain HTTPS endpoints without credentials, query strings or fragments,
  or a simple executable name or the supported 1Password helper. Local arguments
  are limited to an empty list, `--transport stdio` or `--headless --isolated`.
  Headers, environment values and approval fields require manual review.
- The application file and recovery receipt are written with mode `0600`.
  Receipts under `~/.local/state/setup/connections/` hold byte offsets and
  SHA-256 hashes. They contain no settings values. Undo changes to the same
  file in reverse order. A changed file, even a formatting change, stops
  rollback. Review any stale receipt manually. Rollback restores the original
  bytes or removes a file created by the command. Account grants remain separate.
- On success `--json` reports `schemaVersion` 1 and `status`. Exit 0 indicates
  a completed operation, 2 a usage error, and 3 a refused or failed operation.

## Compare all declared connections

Use `setup agents connections --from /path/to/candidate-home --home /path/to/test-home`
to compare a generated candidate tree with a disposable home. The candidate
needs only the same two `.config` locations as a home.
`--json` emits schema version 1. Exit 0 means every declared route matched.
Exit 1 means review is needed, including routes requiring a separate procedure.
Exit 3 means the manifest or home could not be read.

Only known manifest destinations and snippet names are accepted. Generated previews can link into the Nix store. Symlinked live settings,
special, oversized, invalid, or duplicate-key files are reported as unsupported
or unreadable. JSON must be strict JSON, so JSONC needs manual review. An existing OpenCode JSONC file, OpenCode
layout ambiguity and Pi name aliases need manual review. The report gives counts,
not settings, endpoint values, credential material, paths, names of current-only
servers, or parser error details. Counts of changed entries and extra fields may
overlap. A match means declared keys match, with no extra nested settings or
current-only entries; it does not verify availability or runtime behavior.
Omitted renderer entries always need review. Existing extra fields, including
stale arguments and authentication settings, also require review.

For Codex use `setup agents diff` and review the full plan before
`setup agents apply`. For Claude Code use [`setup login claude-mcp`](../docs/integrations.md#mcp-servers), its native `claude mcp add-json --scope user`
or an explicit `--mcp-config` file at invocation. For VS Code open
**MCP: Open User Configuration** in the intended profile. Grok Build’s TOML
is supported only by the read-only comparison.
