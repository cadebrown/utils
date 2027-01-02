# Provider selection

A provider can have a browser account, license, CLI session, API key and several agent integrations. Keep the relationship in one private record. The built-in [sign-in routes](integrations.md) own actual authorization and verification. Machine services remain in [services](services.md).

## Start with the task

```sh
setup accounts
setup accounts find dns
setup accounts show cloudflare
setup accounts --group cloud --json
setup accounts gaps --json
setup accounts login cloudflare --route cloudflare --plan
setup accounts verify cloudflare --route cloudflare
```

The first five commands are offline. They inspect only local files, selected routes and executable names. A gap means a declared program, skill or route is unavailable, with exit code 1. A clean result does not prove authorization. A portal may have no scriptable login. Human-only entries cannot declare sign-in routes. For a provider with multiple routes, select one explicitly so verifying the CLI never silently requests another grant.

## Audit sign-in evidence

```sh
setup accounts audit
setup accounts audit --group cloud --access operate --live
setup accounts audit --group finance --json
```

The default audit contacts no provider. It reports local prerequisites separately from sign-in. A statement reader with its tools installed can still say `unverified · no named route`. A browser, portal or connector requires its own check.

`--live` applies both filters before checking each eligible native route once. The existing identity checks can contact providers or refresh a CLI session. They never start a login. Personal-only records, the optional bot, vault routes, 1Password, MCP connections (including disabled ones), unselected routes and non-native workflows remain unverified. A passing CLI check covers only that route. It establishes neither the machine identity nor permission to write.

JSON reports `local_gaps`, `requested_access`, `verified_routes`, `unverified_routes` with reasons, and `unverified_path` for manual paths. For example, a verified `cloudflare` CLI can coexist with an untested `cloudflare-api` vault route. Offline success means the inventory was read. A live audit returns 1 for an empty selection, local gaps or any unresolved route or path. Use `setup accounts verify` for one route or `setup accounts headless` for a supported machine check.

## Select providers privately

Save a UTF-8 TOML manifest at `~/.config/setup/providers.toml` or set `SETUP_PROVIDERS` to its absolute path. Use a different private selection for each context. A minimal example using two [online integrations](integrations.md#selection) follows.

```toml
schema = 1

[provider.cloudflare]
name = "Cloudflare"
group = "cloud"
access = "operate"
via = "native"
scope = "Review Workers, storage and DNS for an explicit account."
tools = ["cf", "wrangler", "cf-inventory"]
skills = ["cloudflare-operations"]
routes = ["cloudflare", "cloudflare-api"]
labels = ["domains", "workers"]

[provider.bank]
name = "Example bank"
group = "finance"
access = "read"
via = "statement"
scope = "Review a local statement export."
tools = ["setup"]
skills = ["finance-review"]
```

The route names must match selections in the separate integration manifest. Omit `cloudflare-api` until you have selected a dedicated machine vault reference. Use `setup accounts find` to discover eligible capabilities. Choose dynamically by scope, privacy, availability, cost and task. A project-specific preference can narrow the choice.

| Access | Intent within the authorized task |
| --- | --- |
| operate | Use the selected workflow and respect any required approvals. |
| prepare | Stop at analysis, draft or preview. |
| read | Retrieve and analyze records. Leave remote state alone. |
| personal | Keep the relationship discoverable. Hand account operations to the owner. |

The scope is agent guidance. Only the provider's actual grant and local authorization controls enforce access. The registry contains no executable actions. Keep sensitive fields, keys, sign-in URLs and message contents out of it. Use optional `record` for a non-secret handbook or app pointer. CLI and JSON results can expose selected provider names, so keep them private.

## Verify access without a desktop

First verify [machine enrollment](integrations.md#unattended-1password-access). A machine account can see every item in the assigned vault, so keep its scope narrow. No startup script should retrieve credentials. On an authorized host use one named probe at a time.

```sh
setup auth machine status
setup auth machine verify
setup accounts headless cloudflare
setup accounts headless gitlab
setup accounts headless huggingface
```

The last three checks require a matching provider entry, a matching route and a nonempty machine credential. They read identity through a fixed CLI command, without a desktop fallback. They emit no raw account response. For a selected provider with a supported API token, deliver just that credential to one trusted, explicitly requested process, for example `setup auth run cloudflare-api -- cf auth whoami`. Run from a trusted directory. Check the account, zone and permissions privately before a write. Normal direct CLI sign-in remains independent. Use an existing native OAuth session if it works over SSH, and repeat a small read after an actual reboot. A device login can require a new browser approval after expiry.

For CLI coverage use `cf-inventory check`, for statement exports see [statements](statements.md), and for a release start with [trusted publishing](https://github.com/cadebrown/utils/tree/main/templates/registry-release). These commands do not issue tokens, enroll repositories, change account permissions or schedule jobs.

Use `platform_tools.macos = ["example-tool"]` or `platform_tools.linux` inside a provider entry to require an executable only on one platform. These lists extend the common tools for that host.

The headless Cloudflare probe calls `cf user tokens verify` for a user API token and requires an active response. Use the account-specific verification endpoint for account-owned tokens instead. The machine runner clears inherited environment variables. To select an account explicitly, pass its verified non-secret ID to the child with `setup auth run cloudflare-api -- /usr/bin/env CLOUDFLARE_ACCOUNT_ID="$id" wrangler whoami`. Check resource scope separately. This command can display account details. Keep the output private.

## Use a workstation from SSH without a desktop keyring

Select `machineClients = [ "cf" "wrangler" "glab" ];` in a workstation profile that
already contains the corresponding packages. The default is an empty list.
An administrator still needs to enroll each machine separately and the owner
must authorize the provider scopes. Only a vault reference belongs in the
private selection. The Nix build contains the client names and executable
paths, never account IDs or credentials.

The opt-in launcher uses a fixed program from the profile for each call.
It runs a short list of account-wide reads from a neutral directory, so they
do not load the current project's settings. The checks below show the forms
that use the machine grant. The account ID is an explicit nonsecret input.

```sh
cf auth whoami
CLOUDFLARE_ACCOUNT_ID="$account" cf d1 list
CLOUDFLARE_ACCOUNT_ID="$account" wrangler d1 list --json
glab auth status
glab api user
glab api projects/1234
```

Native sign-in, help, completions, local builds, hooks and nonstandard targets
stay native. Use `SETUP_NATIVE_AUTH=1` for the original client. Explicit CI
credentials also keep priority. `setup auth verify cloudflare gitlab` checks
the independent native sessions. `setup accounts headless cloudflare` and
`setup accounts headless gitlab` verify the unattended route. A personal
session may be signed out on a remote host while its machine checks pass.

For other approved operations, use the trusted project's normal CLI through
`setup auth run --machine cloudflare-api -- cf …` or
`setup auth run --machine gitlab-api -- glab …`. Check the project, account,
host, target and any child processes first. These programs can run project code.
The runner clears unrelated environment and passes only one selected secret
to the intended process. A missing field, denied grant or expired enrollment
must be resolved in that identity. Never retry with a broader credential.

Keep the independent vault and provider expiration dates. Test renewal with
a known read after updating the field and before revoking its predecessor.
The GitLab project index can require a broader scope than a specific
`projects/ID` read. Test the intended project directly.
