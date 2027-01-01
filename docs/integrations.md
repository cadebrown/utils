# Online accounts and sign-in

Run `setup auth tui` to review access on this machine. It opens without contacting providers. Use a provider's CLI first when it supports the task. A separate MCP grant is useful when the client needs a capability the CLI lacks. Use [services](services.md) to check running processes and infrastructure.

## First run

For a first GitHub connection, inspect the plan, check the current identity and sign in only if needed. Substitute another selected ID from the plan for a different provider.

```sh
setup login --plan --all
setup auth verify github
setup login github
setup auth verify github
```

`setup login` and `setup auth login` share a queue. With no names they walk the selected integrations. Add `--all` to include agent clients. For a shorter queue, use `setup login github cloudflare`. **Enter** starts the proposed action, **s** skips and **q** stops. Rerunning the command checks existing sessions and skips working ones. Vault fields and the optional GitHub App have separate checks.

Use `--auto` for a guided sequence in a terminal. Even when you name a route, automatic sign-in requires an explicit signed-out result. For an inconclusive check, review the provider's status before retrying interactively. The provider still handles consent, account choice and MFA. Timeouts and wrong-account results stop even a forced login. Reserve `--force` for a named account you intend to reauthorize.

## Dashboard

`setup auth tui` and `setup login --tui` open the same terminal dashboard. Start with **/**, search for a name or ID, press **Enter** to finish searching, then **v** to check the selected route. Read the confirmation and press **y** to proceed. A live check may contact the service or request a vault unlock.

| Keys | Action |
| --- | --- |
| **↑ ↓** or **k j** | Select a route. **g** and **G** jump to the first and last match. |
| **Tab** or **Shift+Tab** | Cycle through available groups. |
| **v** or **V** | Verify one route or all installed CLI rows matching the current filters. **Esc** stops the batch after the current check. |
| **Enter** or **l** | Start a supported sign-in. The native client takes over the terminal, then setup checks the result. |
| **r** | Renew a supported session. |
| **?**, **Esc**, **q** | Read help, clear a filter or leave the dashboard. |

The batch skips devices, harnesses, MCPs, bot accounts and individual vault fields. It can check the 1Password CLI itself. For an unavailable action, follow the row's next step.

## Renewal and remote sessions

Sessions expire or get revoked. Run `setup login` again at any time. It checks each account, skips the ones that still work and asks about the rest.

Use `setup auth refresh google` for an explicit Workspace refresh. The command also accepts `github` for GitHub's own refresh flow, `1password` for desktop sign-in and `cloudflare` to force a new Cloudflare sign-in. List one or more supported IDs. Keep the terminal open and verify the result. Other providers manage renewal through their own clients.

- **GitHub over SSH.** Run `setup login github` on the remote host. Open [GitHub device activation](https://github.com/login/device) on your local computer and enter only the code from your own terminal. The remote flow [prints the address](https://github.com/cli/cli/blob/v2.108.0/internal/authflow/flow.go) and leaves your clipboard alone. If verification times out, check connectivity and unlock the remote desktop's login keyring before starting another session.
- **Cloudflare and GitLab.** SSH sessions use device authorization. Cloudflare keeps its keyring enabled. [GitLab CLI](https://docs.gitlab.com/cli/auth/login/) can fall back to plaintext storage if the keyring is unavailable. Check the keyring first.
- **Google Workspace.** Use an existing [Desktop app OAuth client configured for AI-powered agents](https://developers.google.com/workspace/guides/workspace-cli). Configuring a replacement client with `gwscli auth setup` discards existing grants. Confirm the correct account before adding scopes. The browser must reach the temporary callback on the host running `gwscli`. Use that host's browser or forward only the announced loopback port for the duration of the sign-in. The client normally refreshes existing scopes automatically.

## Google Workspace

For a personal Google account, use [Personal Mode](https://developers.google.com/workspace/guides/workspace-cli#quick-setup-personal-mode) to register a single-user Desktop OAuth client for AI agents. Review the project and APIs in Google's console. Store the downloaded file in a private directory outside Git and Nix. On a new host, run `gwscli auth status` before registering the client. Use `gwscli auth setup` only for initial registration or a deliberate replacement. It removes existing local grants. Keep a separate session on each host.

Select `google` in the manifest. The default reads a single page of recent Drive metadata with content snippets disabled. For read access to Gmail too, add `"google_gmail": true` at the top level. This also checks one page of Gmail thread IDs. Neither check prints the results. Use `setup login --plan google` to inspect the choice, `setup login google` to request access and `setup auth verify google` to recheck it. A connection in an agent app or Google Cloud CLI is independent.

For a personal editing profile, set `"google_edit": true` instead. This includes Gmail. Preview the requested permissions with the pinned CLI.

```sh
gwscli auth login drive gmail docs sheets slides calendar tasks people --print-scope-only
```

This selection allows Gmail sending, drafts, label and filter changes, Calendar management, document and task editing, and reading contacts. [Drive file writes](https://developers.google.com/workspace/drive/api/guides/api-specific-auth) apply only to files the app creates or has been given access to. Google Chat writes require an organization account. Decide which external actions need confirmation independently of OAuth. The check confirms the selected scopes and the two reads. It never sends, edits, shares or deletes anything. A failed read with a valid grant calls for checking API availability before reauthorizing.

## Selection

Without a selection the CLI lists its built-in providers. Select a subset in `~/.config/setup/integrations.json` or point `SETUP_INTEGRATIONS` at another manifest. This synthetic example selects an automation identity separately from an interactive one.

```json
{
  "schema": 1,
  "integrations": ["1password", "github", "github-app", "google", "cloudflare"],
  "github_user": "example-user",
  "github_repo": "sample",
  "references": { "exa": "op://Example/Search/credential" },
  "mcp": ["example"]
}
```

Select a name from the table below. The manifest cannot supply executable commands. For GitHub App configuration use the [repository guide](https://github.com/cadebrown/utils/tree/main/integrations/github) or the local `integrations/github/README.md` in the source tree.

| ID | Native flow and check |
| --- | --- |
| 1password | [Desktop CLI integration](https://developer.1password.com/docs/cli/app-integration/) and `op whoami`. Enroll the app first. Keep the recovery kit separate. |
| github | [GitHub CLI web sign-in](https://cli.github.com/manual/gh_auth_login). Reads the authenticated login at github.com without ambient GitHub tokens and compares it to the optional expected username. |
| github-app | Explicit `setup github` commands for an installed App. Existing Git and gh identities stay in place. `github_repo` selects the repository for a targeted integration check. Keep it equal to the configured repository for a pinned installation. |
| google | The [Workspace route](#google-workspace) uses Google's official `gwscli` for Drive, optional Gmail and the opt-in editing profile. |
| google-cloud | Google Cloud CLI. The check asks for a fresh session without showing the token, because an expired account still appears in the list. Check access to the intended project separately. |
| cloudflare | [Cloudflare CLI](https://developers.cloudflare.com/cf/get-started/). Checks authenticated status and token validity. Environment tokens are labeled separately from named profiles. |
| gitlab | glab login and an authenticated user read on gitlab.com. |
| codex, claude | The selected client's own login status. Model access and billing remain separate. |
| tailscale | The local client's running connection. It does not prove a particular peer accepts SSH. |
| huggingface | The hf CLI's signed-in user. |

## Connectors and agent clients

`mcp` entries name the servers that need a sign-in. `setup auth verify mcp-example` inspects the Codex registration without calling the server. An OAuth record or a bearer route still needs a permitted read through the actual client. Disabled entries stay disabled. A local process or external helper retains its own authentication method.

Direct MCP sign-in requires an enabled, recognized endpoint that explicitly reports a missing login. The supported endpoints are the Cloudflare API and the Hugging Face login endpoint. Check the provider CLI first for GitHub, Workspace and Google Cloud. Their connectors can require separate client registration. Use `setup agents connections` to compare the selected routes with each client.

**Shared sign-ins.** GitHub, Google Cloud and Hugging Face connections in Claude Code and Codex can [reuse the CLI sign-in](../agents/adapters.md#credentials-and-recovery). They need no separate login. Codex reports them as an external helper.

**Claude Code.** When `claude` is selected, `claude-mcp` compares the generated server list with Claude Code's own list. `setup login claude-mcp` shows the differences, then adds missing servers through `claude mcp`. It replaces an entry only to add a header command to an otherwise identical plain URL. An entry with other differences is reported and kept. A server from `mcp` that needs its own sign-in appears as `claude-mcp-example`. Codex receives its list through `setup agents apply`.

Setup never adds a server that cannot sign in, such as a Workspace endpoint without a registered client. A local entry would [hide the claude.ai connector](https://code.claude.com/docs/en/mcp#use-mcp-servers-from-claude-ai) at the same URL.

Use `setup login --plan --all` to discover `harness-` IDs. For Grok Build v2, run `setup auth verify harness-grok-build` to check the terminal. The CLI checks the explicit account banner from `grok models`. An empty home on 2.0.31 reported a successful process exit even while signed out. Ambiguous output remains unverified. Run `setup login harness-grok-build` for sign-in. An SSH session selects the native device-code flow.

The Grok Build editor keeps the `harness-cursor` identifier, its own account and its existing `.cursor` files. The retired `harness-cursor-cli` no longer appears in the login queue. Existing settings and account data stay on disk.

Some clients support native login but cannot report a verifiable session. Review the client's account, provider and selected model. No model request is needed to open the dashboard.

## Secrets and automation

API key references support baseten, openrouter, runway, gitlab-api, context7, exa, firecrawl, tavily, deepgram, elevenlabs, resend, gemini, wolframalpha, openai, anthropic, cloudflare-api and huggingface-api. Store the intended key in a concealed field. Set the exact vault, item and field reference, then run `setup integrations check exa`. This verifies item availability only. To use a key, run `setup auth run exa -- your-search-command`. [1Password CLI](https://developer.1password.com/docs/cli/reference/commands/run/) resolves the selected reference for that command and its descendants. Other recognized key variables and inherited vault references are removed. The process can still access ordinary user files and other ambient credentials. Only launch trusted programs.

For unattended access prefer a dedicated provider identity with per-resource permissions, such as a [Cloudflare account token](https://developers.cloudflare.com/fundamentals/api/get-started/account-owned-tokens/) or [Google Cloud service account](https://cloud.google.com/iam/docs/service-account-overview). A personal mailbox or an interactive OAuth session may still require an individual grant. Never copy an interactive token cache between machines.

## Unattended 1Password access

The CLI works without a desktop. For a one-off interactive SSH session, [manual account sign-in](https://www.1password.dev/cli/sign-in-manually) requires the account password and Secret Key on initial enrollment. Its session expires after 30 idle minutes. Leave desktop integration enabled on workstations that use it. For a scheduled job or a host at the login screen, use the separate machine path below.

Keep personal logins and SSH identities in the desktop app. A locked desktop can keep a user command from retrieving a secret. For background work, create a dedicated automation vault and a separate read-only [service account](https://www.1password.dev/service-accounts/get-started) per machine. Any process that can use that machine identity can access its entire authorized vault. Exclude unrelated items and never put the bootstrap token in that vault, a repository, shell history or the Nix store.

Set `machine_vault` in the private integration selection to the exact automation vault name. At least one reference must match. For instance, a value of `Example Automation` routes `op://Example Automation/Search/credential` through the machine account. Other vaults use personal access. An expired or missing machine enrollment blocks its routes. Check the read-only grant at issuance. A matching vault name alone cannot verify the account's permissions.

1. Run `setup auth machine preflight` on the target before issuing a token. This uses a disposable test value. The Mac uses its login keychain. Linux requires per-user systemd credential encryption with a host key and TPM. A locked login keychain or a changed application signature can still require interaction on a Mac.
2. Arrange protected delivery of the new service account token directly to the standard input pipe of `setup auth machine enroll --days 90`. Match the actual lifetime selected at the provider. Use zero only for an explicitly non-expiring account. Enrollment is create-only. Do not paste a token into a command or send it to a terminal. Check recovery and revocation procedures before creating the account.
3. Run `setup auth machine status` for local expiry information, then `setup auth machine verify` to confirm that only the selected vault is visible. Use `setup auth verify --vault` to test fields. Finally, test the intended service operation separately. A nonempty reference alone cannot prove the service accepts its value.
4. Run `setup auth run exa -- your-search-command` to deliver a selected field to one trusted program. The machine path checks the visible vault first, then resolves commands from the active Home Manager generation and system directories. Use an absolute path for other trusted binaries. The provider process receives the service credential, and the workload runs with that variable removed. Direct `op` and interactive account checks keep the user's identity.

The expiry reminder is local metadata. Revocation, rotation and permission changes belong to 1Password. Existing records are never overwritten automatically. For machine replacement, provision an independent service account, verify it and revoke the old grant at the provider.

## Reports and recovery

| Command | Evidence |
| --- | --- |
| `setup auth status --json` | Offline inventory, like `setup integrations`. Config reports local presence. A question mark means unknown. |
| `setup auth verify github google --json` | Live report for the named routes. Without IDs, verify checks the selected integrations. Add `--all` for harnesses. |
| `setup auth doctor --json` | Live diagnosis including harnesses, with `schemaVersion`, `passed`, `total` and `routes`. |
| `setup auth verify --vault` | Checks just the selected vault routes. An unavailable identity blocks dependent checks. For one item, use `setup auth verify exa`. |
| `setup doctor --json` | Machine, integrations and services. Add `--check` for live checks. |

Broad auth reports defer the bot and individual vault fields by default. Name the bot explicitly to check it. Exit 1 means the requested verification was incomplete or failed. Inspect each row for missing software, disabled routes, unknown access and account mismatches. Invalid selections and execution errors can return 3. Keep reports private. The native provider can display a one-time code or personal details during sign-in. Never copy those prompts into a report.

If a provider fails, inspect its own sign-in screen and confirm the active account before retrying. Restore a previous selection to revert routing. Revoke provider grants separately. Removing this CLI leaves provider tokens and vault items in place.
