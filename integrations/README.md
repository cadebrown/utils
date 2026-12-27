# Google Workspace, Cloudflare and local conversation history

Import `./integrations` with `{ inherit pkgs; }` to get packages and home-relative file contents. The profile includes the Cloudflare CLI, cloudflared and Memex. The development profile supplies Wrangler. Add `withGoogle = true;` and allow the unfree package named `gwscli` in the consumer's Nixpkgs policy for the Google binary. Hosted Google access works independently. No sign-in, server registration, indexing job or deployment runs during setup.

The profile owns `~/.memex/config.toml`, the guide and discovery files under `~/.config/agents/`, and three skills under both `~/.agents/skills/` and `~/.claude/skills/`. Review existing files for conflicts before adopting. For a standalone installation use the upstream installers linked below, copy the desired skill directories into your client's skill root and review `memex.toml` before choosing it as your Memex config.

## Google Workspace

Use a connected app for a one-off request it supports. Choose [Google's CLI](https://developers.google.com/workspace/guides/workspace-cli) for local pipelines and schema inspection. Choose [hosted MCP](https://developers.google.com/workspace/guides/configure-mcp-servers) for client-native tool discovery and approvals. Each method has its own authorization state.

**CLI.** Check `gwscli version` and `gwscli drive search_files --schema` offline. For a personal setup, create a Desktop OAuth client with Google's personal onboarding, enable the relevant APIs and MCP services and keep the downloaded client file private. On a machine with a local browser, run the following steps when ready to authorize a Drive search.

```sh
gwscli auth setup --oauth_client_file="$client_file"
gwscli auth login drive search_files
gwscli auth status
gwscli drive search_files --query="title contains 'sample'" --excludeContentSnippets --pageSize=3
```

Set `client_file` to the downloaded JSON path first. The last call reads live file metadata. For broader read-only tasks, review `gwscli auth login --bundle=readonly` before granting it. Use `gwscli auth logout` to revoke tokens.

**Hosted MCP.** The adjacent `mcp-endpoints.json` is a service directory. Pick one URL and add it as a remote HTTP server in your client. For example, from this directory run `sh discover-workspace.sh drive` with curl and jq. This sends only an anonymous `tools/list` request to Google. The installed copy is at `~/.config/agents/discover-workspace.sh`.

1. Configure Google's project and OAuth client for the selected product. Enable both the API and MCP service, set the AI-powered agent option and register the exact callback URI supplied by your client. Google requires a preconfigured client for this flow. Keep client secrets in the client's private credential storage.
2. Use the listed `/mcp/v1` endpoint with a host that supports [form elicitation](https://developers.google.com/workspace/guides/mcp-elicitation). For an incompatible host, check that service's documented limitations before considering `/mcp/v1self`. People exposes only `/mcp/v1`.
3. Sign in with minimal [tool scopes](https://developers.google.com/workspace/guides/mcp-server-tools). Confirm access with a permitted read against a known resource. Public discovery alone cannot establish it. For 401/403 check the account, scopes, client settings, enabled services and administrator policy. Disconnect and revoke access separately when retiring the integration.

## Cloudflare

Use [cf](https://developers.cloudflare.com/cf/) for `cloudflare.config.ts` and account operations, [Wrangler](https://developers.cloudflare.com/workers/wrangler/commands/) for existing Wrangler projects and [cloudflared](https://developers.cloudflare.com/tunnel/features/locally-managed-tunnels/configuration-file/) for Tunnel. Check `cf --version`, `wrangler --version` and `cloudflared --version`. Inspect project scripts and remote bindings before local tests. Run the matching CLI's `deploy --dry-run` in an existing project. No account is needed to validate a local ingress file.

Only for account work, choose the intended profile and use `cf auth login` or the project's existing authentication. If an agent needs [hosted API tools](https://developers.cloudflare.com/agents/model-context-protocol/cloudflare/servers-for-cloudflare/), connect the catalog's Cloudflare URL via Streamable HTTP and limit OAuth permissions. This endpoint can modify real resources. Granting access does not authorize a deployment.

## Search previous conversations

[Memex](https://github.com/nicosuave/memex) stores a derived index under `~/.memex`. Treat it as private even with [redaction](https://github.com/nicosuave/memex/blob/v0.43.5/docs/configuration.md) enabled. The supplied config turns off automatic refresh, update checks, embeddings and plaintext reasoning. Review source locations and exclusions before indexing. Use a private directory and refresh only selected sources on demand.

```sh
memex index --only-source codex --only-source claude --no-embeddings --non-interactive
memex index stats --non-interactive
memex search 'sample palette' --machine local --unique-session --limit 5 --non-interactive
```

Repeat `--only-source` for other approved providers such as `pi`, `cursor` or `opencode`. A search can miss recent work until the next refresh. Removing the profile leaves the index and original conversations in place.

## Verify and maintain

From this checkout run `sh integrations/test.sh` with Memex, cf, cloudflared and jq on PATH. Add `--google` to require the CLI schema check. Tests create an isolated home and use synthetic transcripts and ingress rules. The optional network discovery check above is separate.

For upgrades review [Memex releases](https://github.com/nicosuave/memex/releases) and [Google CLI changes](https://developers.google.com/workspace/cli/release-notes). Check each platform asset against its release digest when supplied. Inspect the version on the target system and compute each fixed hash with `nix hash file FILE`. Update the version, binary hashes and corresponding license or documentation hashes together in the package recipes. Google's download paths move, so fresh builds can fail after upstream changes. Keep a previous local generation for rollback. The Google binary is for local installation only here. Keep it out of public caches. Its Linux build requires x86-64-v2.

Re-evaluate both targets and run their install checks and the synthetic tests before adoption. To remove, deselect the module and review managed file removals. Revoke any account grants separately. Preserve local credentials and indexes unless their deletion is intended.
