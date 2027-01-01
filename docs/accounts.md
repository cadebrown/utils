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
