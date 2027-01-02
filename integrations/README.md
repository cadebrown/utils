# Google Workspace, Google Cloud, Cloudflare and local conversation history

Import `./integrations` with `{ inherit pkgs; }` to get packages and home-relative file contents. The profile includes the Cloudflare CLI, cloudflared and Memex. The development profile supplies Wrangler. Add `withGoogle = true;` and allow the unfree package named `gwscli` in the consumer's Nixpkgs policy for the Google binary. Hosted Google access works independently. No sign-in, server registration, indexing job or deployment runs during setup.

The profile owns `~/.memex/config.toml`, the guide and discovery files under `~/.config/agents/`, and three skills by default under both `~/.agents/skills/` and `~/.claude/skills/`. Review existing files for conflicts before adopting. For a standalone installation use the upstream installers linked below, copy the desired skill directories into your client's skill root and review `memex.toml` before choosing it as your Memex config.

## Google Workspace

Start with [Google's CLI](https://developers.google.com/workspace/guides/workspace-cli) for supported operations, including one-off requests. Choose [hosted MCP](https://developers.google.com/workspace/guides/configure-mcp-servers) for missing capabilities, client-native tool discovery or approvals. Each method has its own authorization state.

**CLI.** Check `gwscli version` and `gwscli help` offline. The [CLI discovers schemas at runtime](https://developers.google.com/workspace/guides/workspace-cli#discover-commands-and-schemas), so `gwscli drive search_files --schema` can contact Google even though it performs no search. For a personal setup, create a Desktop OAuth client with Google's personal onboarding, enable the relevant APIs and MCP services and keep the downloaded client file private. On a machine with a local browser, run the following steps when ready to authorize a Drive search.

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

## Google Cloud

Set `options.integrations.withGoogleCloud = true;` for the [Google Cloud SDK](https://docs.cloud.google.com/sdk/docs/components), including `gcloud` and `bq`, and the Google Cloud skill. This selection is independent of `withGoogle` for Workspace. Use Nix to update the SDK. Try these in a fresh home before choosing an account.

```sh
gcloud version --format=json
gcloud run services list --help
gcloud projects list --help
gcloud storage ls --help
bq version
```

Choose individual [hosted connections](https://docs.cloud.google.com/mcp/supported-products) through `agent-services.nix` when the client supports their sign-in flow. The four service names are `cloud-run`, `cloud-resmgr`, `cloud-storage` and `bigquery`. Cloud Storage uses `/storage/mcp`. A Workspace endpoint has a different URL and a different grant.

The templates supply URLs only. [CLI credentials](https://docs.cloud.google.com/sdk/docs/authorizing), application default credentials and [remote MCP authentication](https://docs.cloud.google.com/mcp/authenticate-mcp) are separate. Google does not support dynamic client registration for these servers. Claude Code and Codex reuse the active `gcloud` sign-in through [`cliAuth`](../agents/adapters.md#credentials-and-recovery). Use the CLI or a compatible authorized client elsewhere. A connected status proves little here, because Google lists tools without a sign-in. Check a permitted read. Keep tokens, billing details, account names and provider grants outside generated files. Review disabled services and permissions with the project owner before changing them.

## Cloudflare

Use [cf](https://developers.cloudflare.com/cf/) for `cloudflare.config.ts` and account operations, [Wrangler](https://developers.cloudflare.com/workers/wrangler/commands/) for existing Wrangler projects and [cloudflared](https://developers.cloudflare.com/tunnel/features/locally-managed-tunnels/configuration-file/) for Tunnel. Check `cf --version`, `wrangler --version` and `cloudflared --version`. Inspect project scripts and remote bindings before local tests. Run the matching CLI's `deploy --dry-run` in an existing project. No account is needed to validate a local ingress file.

Only for account work, choose the intended profile and use `cf auth login` or the project's existing authentication. If an agent needs [hosted API tools](https://developers.cloudflare.com/agents/model-context-protocol/cloudflare/servers-for-cloudflare/), connect the catalog's Cloudflare URL via Streamable HTTP and limit OAuth permissions. This endpoint can modify real resources. Granting access does not authorize a deployment.

## Search previous conversations

[Memex](https://github.com/nicosuave/memex) stores a derived index under `~/.memex`. Treat it as private even with [redaction](https://github.com/nicosuave/memex/blob/v0.43.5/docs/configuration.md) enabled. The default configuration turns off automatic refresh, update checks, embeddings and plaintext reasoning. Selecting history sources adds a separate watcher. Review source locations and exclusions before indexing. Use a private directory and refresh only selected sources on demand.

```sh
memex index --only-source codex --only-source claude --no-embeddings --non-interactive
memex index stats --non-interactive
memex search 'sample palette' --machine local --unique-session --limit 5 --non-interactive
```

Repeat `--only-source` for other approved providers such as `pi`, `cursor` or `opencode`. A search can miss recent work until the next refresh. Removing the profile leaves the index and original conversations in place.

## Keep a local index fresh

For a standalone profile without a service, leave `history.sources` empty. For a Home Manager workstation, select the sources whose local records you intend to index. The following example assumes the `integrations` capability is enabled.

```nix
{
  options.integrations.history = {
    sources = [ "codex" "claude" "cursor" "opencode" "pi" "copilot" "grok" "antigravity" "kimi" ];
    excludePaths = [ "**/skip-this/**" ];
    redact = true;
  };
}
```

The [watcher](history-service.nix) runs in the foreground under the user's launchd or systemd manager. Use a single service per data root. Check for an existing installation first. Run `memex index stats --non-interactive` after activation. Inspect the ingestion status, errors and recency. Check a distinctive phrase from a disposable conversation. File events trigger updates, with a 15-minute rescan for missed events. A source name limits ingestion. Removing it does **not** erase old entries. Disabling the service also preserves existing data.

The service starts with a minimal environment, uses the default user directories and disables network listeners, sync credentials, model downloads and release checks. For a nonstandard client home, set an explicit absolute location such as `sourceHomes.CODEX_HOME = "/example/other-home";`. See [permitted variables](history.nix). Shell variables from the launching terminal are deliberately absent. Confirm the source locations before adoption. Use separate machines or user accounts for unrelated trust contexts.

The [0.43.5 format table](https://github.com/nicosuave/memex/blob/v0.43.5/README.md) describes available transcripts. A provider can have several formats. Shared editor and CLI names alone do not establish coverage. Antigravity supports available projections. Search saved Claude project memory and supported Codex notes separately with `--content memories` or add `--content all`. Arbitrary notes are outside this discovery mechanism. No browser import is selected.

**Privacy and retention.** Leave credential filtering on unless exact searchable text is worth the extra exposure. In synthetic tests it suppressed a sensitive file result, including ordinary diagnostic text, while a memory document remained searchable. Setting `redact = false;` disables filtering on ingestion. The default egress filter is independent. Terminal clients can still read matching text directly. Keep the entire data root private. The index follows confirmed source deletions. Changing filters may require refreshing the index. Neither credential filtering nor the index replaces a backup or access controls.

For a disposable test use `python3 integrations/test_history.py --memex "$(command -v memex)"`. This runs the generated command in temporary homes with both filter settings. It checks one format per selected provider, saved memories, an excluded path and a transcript edit. No real history or service registration is used.

## Optional agent services

[The isolated Nix server](mcp-nixos.md) uses a hash-pinned wheel set, so Nix and editor queries can run without a Python environment from a previous setup.

The [service directory](agent-services.nix) selects remote URLs and local commands. Pass `services.servers` as the profile's `servers` and add `services.packages` to `extraPackages`. The selection starts empty. Confirm account access separately. The local [Nix](https://github.com/utensils/mcp-nixos), [Lean](https://github.com/oOo0oOo/lean-lsp-mcp) and [Playwright](https://github.com/microsoft/playwright-mcp) commands need their own tools and project prerequisites. The full workstation sends Playwright MCP to the shared `agent-chrome` profile. Isolated browser launches remain the project-test path. Remote choices include [OpenAI documentation](https://developers.openai.com/learn/docs-mcp), [public code search](https://mcp.grep.app), [DeepWiki](https://deepwiki.com/), [Asta](https://allenai.org/asta/resources/mcp), [Hugging Face](https://huggingface.co/mcp) and the providers listed above. Review the [connection report](../agents/connections.md) before authorizing clients. A server declaration grants no permission to send a message or change a resource.

## Verify and maintain

From this checkout run `sh integrations/test.sh` with Memex, cf, cloudflared and jq on PATH. Add `--google` to check the live Drive schema with gwscli. This requires network access and fails if discovery is unavailable or the response lacks the expected `files` field. The Nix package checks its version, Drive service entry and bundled documents locally. Tests create an isolated home and use synthetic transcripts and ingress rules.

For upgrades review [Memex releases](https://github.com/nicosuave/memex/releases) and [Google CLI changes](https://developers.google.com/workspace/cli/release-notes). Check each platform asset against its release digest when supplied. Inspect the version on the target system and compute each fixed hash with `nix hash file FILE`. Update the version, binary hashes and corresponding license or documentation hashes together in the package recipes. Google's download paths move, so fresh builds can fail after upstream changes. Keep a previous local generation for rollback. The Google binary is for local installation only here. Keep it out of public caches. Its Linux build requires x86-64-v2.

Re-evaluate both targets and run their install checks and the synthetic tests before adoption. To remove, deselect the module and review managed file removals. Revoke any account grants separately. Preserve local credentials and indexes unless their deletion is intended.

## Headless workstations

Enable `machineClients` only on hosts provisioned with an independent automation
vault. Start with `setup auth machine status` and `setup accounts headless gitlab`
or `setup accounts headless cloudflare`. Native desktop checks remain separate.
For example, a named GitLab project can be available to a service token even if
the project index is unavailable. Use a fixed project number and confirm scope
before writing. The [account guide](../docs/accounts.md) lists automatic reads,
explicit program launch and the native override. No shell startup reads a secret.
