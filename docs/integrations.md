# Online accounts and sign-in

Use `setup integrations` for accounts and hosted tools. Use [services](services.md) for processes and deployed infrastructure. A tool on PATH, a configuration file, a signed-in profile and a successful provider operation each establish different facts.

## First run

From an SSH terminal, run `setup login github` on the remote machine. Open [GitHub device activation](https://github.com/login/device) on your local machine and enter the code displayed in that terminal. Check the account and requested access there. Keep the SSH connection open until `setup integrations check github` passes.

For this GitHub login only, setup passes `--clipboard=false` and sets `GH_PROMPT_DISABLED=1`. GitHub CLI prints the URL instead of trying to start a browser on the remote desktop. The setup prompt and GitHub’s own consent screen remain in place. Local desktop logins keep their normal behavior. See [GitHub CLI environment options](https://cli.github.com/manual/gh_help_environment) and the [device flow](https://github.com/cli/cli/blob/v2.108.0/internal/authflow/flow.go).

```sh
setup auth status
setup login --plan
setup login 1password github google cloudflare
setup auth login github
setup integrations check github
setup doctor --check --json > report.json
```

`setup login` and `setup auth login` share an interactive queue. With no names they walk the selection in order. A working sign-in is skipped. Enter starts the displayed flow, **s** skips and **q** stops. Rerun to resume. Use `--auto` to start missing sign-ins consecutively without the extra Enter prompts. The native client still owns authorization, account choice, MFA and browser confirmation. A mismatched GitHub account always gets a separate prompt. Use `--force` to reauthorize a working client. Login requires a terminal. Over SSH, or on Linux without a display, MCP sign-ins print an address to open on the device in front of you. An explicit check can contact providers, start local clients or request the vault unlock.

`setup integrations`, `setup auth status`, `setup login --plan` and ordinary `setup doctor` use local evidence only. The Config column shows known file or reference presence. A question mark means the client owns state that this check cannot infer. Reports contain no provider responses, account email, credential values or vault paths. Keep reports private because selected tools and host names can be identifying.

## Sign in again

Provider sessions expire or get revoked. Run `setup login` again at any time. It checks each account, skips the ones that still work and asks only about the rest.

```sh
setup integrations check    # see what stopped working
setup login                 # fix those accounts
```

The Google Cloud check refreshes the session, because a listed account can have an expired sign-in.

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
| google | [Google Workspace CLI](https://developers.google.com/workspace/guides/workspace-cli) named gwscli. Set up the desktop OAuth client as required by the provider, authorize Drive search and try a bounded metadata-only search. A separate gws installation or connected application has independent credentials. |
| google-cloud | Google Cloud CLI. The check refreshes the active account's session without showing the token. Check access to the intended project separately. |
| cloudflare | [Cloudflare CLI](https://developers.cloudflare.com/cf/get-started/). Checks authenticated status and token validity. Environment tokens are labeled separately from named profiles. |
| gitlab | glab login and an authenticated user read on gitlab.com. |
| codex, claude | The selected client's own login status. Model access and billing remain separate. |
| tailscale | The local client's running connection. It does not prove a particular peer accepts SSH. |
| huggingface | The hf CLI's signed-in user. |

### MCP servers

GitHub, Google Cloud and Hugging Face connections in Claude Code and Codex reuse the `github`, `google-cloud` and `huggingface` sign-ins above, so they need no separate login.

When `claude` is selected, `claude-mcp` compares the generated server list with Claude Code's own list. `setup login claude-mcp` shows the differences, then adds missing servers through `claude mcp`. It replaces an entry only to add a header command to an otherwise identical plain URL. An entry with other differences is reported and kept. Codex receives its list through `setup agents apply`.

`mcp` entries name the servers that need a sign-in. Each one appears as `mcp-example` for Codex and `claude-mcp-example` for Claude Code when that client declares it. Codex reports a stored sign-in. Claude Code reports its connection, which proves little for a server that accepts anonymous clients. Review the configured URL before logging in.

GitHub and Google reject automatic client registration. An entry there without a header command or a registered OAuth client reports `needs OAuth client` and never starts a login. Setup leaves such a server out of Claude Code, because a local entry [hides a claude.ai connector](https://code.claude.com/docs/en/mcp#use-mcp-servers-from-claude-ai) at the same URL. Local transports and connections with existing credential helpers retain their client-managed sign-in. Use a permitted operation through the actual client to establish access.

## Secrets and automation

API key references support context7, exa, firecrawl, tavily, deepgram, elevenlabs, resend, gemini, wolframalpha, openai, anthropic, cloudflare-api and huggingface-api. Store the intended key in a concealed field. Set the exact vault, item and field reference, then run `setup integrations check exa`. This verifies item availability only. To use a key, run `setup auth run exa -- your-search-command`. [1Password CLI](https://developer.1password.com/docs/cli/reference/commands/run/) resolves the selected reference for that command and its descendants. Other recognized key variables and inherited vault references are removed. The process can still access ordinary user files and other ambient credentials. Only launch trusted programs.

For unattended access prefer a dedicated provider identity with per-resource permissions, such as a [Cloudflare account token](https://developers.cloudflare.com/fundamentals/api/get-started/account-owned-tokens/) or [Google Cloud service account](https://cloud.google.com/iam/docs/service-account-overview). A personal mailbox or an interactive OAuth session may still require an individual grant. Never copy an interactive token cache between machines.

## Reports and recovery

`setup integrations check` checks native routes and configuration. It leaves vault items and the GitHub App untested unless explicitly named. `setup doctor --json` returns schema 1 with host, machine_ok, integrations and services. Add `--check` for live checks. Integration checks exit 1 for an incomplete or failed report, including unknown authentication. Doctor also exits 1 for a missing or inconsistent machine inventory. The JSON remains readable. Invalid manifests and execution errors exit 3.

If a provider fails, inspect its own sign-in screen and confirm the active account before retrying. Restore a previous selection to revert routing. Revoke provider grants separately. Removing this CLI leaves provider tokens and vault items in place.
