# Preview MCP connections

`setup agents connections` compares the generated client snippets in
`~/.config/setup/desired/` and their routing manifest in
`~/.config/agents/clients.json` with current user settings. It reads local
files only; it does not start a client, resolve environment variables, contact
servers, change files, or establish which profile is actually active.

Use `setup agents connections --from /path/to/candidate-home --home /path/to/test-home`
to compare a generated candidate tree with a disposable home. The candidate
needs the same two `.config` locations as a home, not a complete installation.
`--json` emits schema version 1. Exit 0 means every declared route matched;
exit 1 means review is needed, including routes requiring a separate procedure;
exit 3 means the manifest or home could not be read.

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

Codex uses the separate three-way diff; Claude Code needs the explicit
`--mcp-config` file at invocation; VS Code needs inspection of the active
profile. These routes are reported for manual review. Review all changes and
credentials before merging any settings.
