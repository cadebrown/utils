# Cloudflare operations

Use `cf-inventory` to answer two different questions. Which commands exist in the local Cloudflare CLI? What access does a separately supplied sign-in report? It never executes the resource commands it finds.

## Find a route offline

```sh
cf-inventory check
cf-inventory find 'dns records' patch
cf-inventory find 'workers deployments' --json
cf schema dns records edit
```

The first command validates an explicitly reviewed set of HTTP methods and commands in [routes.txt](src/routes.txt). A changed method fails the check, even if the command still exists. Without arguments, the utility counts operations by group from the installed `cf schema --list`. With cf 1.1.0 the catalog contained 3,020 operations across 131 groups. Those counts can change on upgrade. The catalog covers API operations only. It does not count project actions such as local development or deployment.

`find` matches every search term against the command, method and API path. For example, the DNS lookup above returns:

```text
PATCH   cf dns records edit  /zones/{zone_id}/dns_records/{dns_record_id}
```

## Check an account deliberately

First confirm the selected profile and account privately. Run from a trusted directory. [Project-local versions](https://developers.cloudflare.com/cf/get-started/) can override the global CLI. When multiple accounts are available, give the chosen account ID to only the intended command with `CLOUDFLARE_ACCOUNT_ID`. For zone operations explicitly confirm the matching zone. Preserve profile and environment boundaries across machines.

```sh
setup auth verify cloudflare
cf auth whoami --json | cf-inventory access --json
```

The left-hand command in the pipeline contacts the provider. The right-hand command accepts up to 1 MiB on stdin and emits only authentication flags, the number of accounts, the total scope count and the number of scopes ending in `:write` or `.write`. No missing count is inferred. A synthetic report might yield:

```json
{"authenticated":true,"tokenValid":true,"accounts":2,"scopes":4,"writeScopes":2}
```

A grant is only one input to authorization. Verify the intended account, role, plan and exact operation independently. A GET can return sensitive content. Some queries use POST. Never infer safety or effective write permission from a verb or scope count.

On a fresh machine, review `setup login --plan cloudflare`, then use `setup login cloudflare` interactively. Without setup, use the official `cf auth login` and review `cf auth login --help` for headless options. Wrangler and hosted MCP clients have separate sign-ins. For CI, use the provider's [scoped token guidance](https://developers.cloudflare.com/cf/ci/). Keep tokens outside projects, Nix and logs.

## Pick the right operation

These are **local search terms**, never resource identifiers. Inspect the resulting schema with `cf schema` and its flags using the discovered command's `--help`. The [agent guide](https://developers.cloudflare.com/cf/agents/) describes discovery, preview and application. Use the provider's `--dry-run` where available. Keep previews that contain request data private.

| Task | Start with `cf-inventory find` | Verify before changing anything |
| --- | --- | --- |
| Registration and DNS | `registrar registrations`, `dns records`, `zones settings` | Registrar, zone, renewal, DNSSEC delegation and mail routing separately |
| HTTPS, rules and traffic | `ssl certificate-packs`, `rulesets`, `cache`, `load-balancers`, `turnstile` | Zone versus account, matching rules, cache scope, rollback |
| Workers and sites | `workers deployments`, `workers versions`, `builds`, `pages` | Actual project configuration, account, environment, bindings and previous version |
| Containers and coordination | `containers applications`, `queues`, `workflows`, `durable-objects` | Region, migrations, consumer impact and retained data |
| Data | `d1`, `r2 buckets`, `kv namespaces`, `hyperdrive`, `pipelines` | Remote versus local store, export and restore path |
| AI and search | `ai models`, `ai-gateway`, `ai-search`, `vectorize`, `browser-run` | Model availability, metering, data classification and egress |
| Access and network | `zero-trust access`, `zero-trust gateway`, `network routes`, `tunnels` | A second recovery path, authentication boundaries and endpoint reachability |
| Mail and media | `email-routing`, `email-sending`, `images`, `stream`, `realtime` | Ownership, delivery destination, publication and cost |
| Observability | `o11y`, `logpush`, `rum`, `alerting`, `audit-logs` | Sensitive data in traces, retention and destinations |
| Account management | `accounts members`, `billing spend-policies` | Separate human approval for role or billing changes |

For an existing [Wrangler project](https://developers.cloudflare.com/cf/wrangler/), use its locked project command for building and deploying. Resource commands in `cf` do not inherit its Wrangler account. For tunnels, use `cloudflared tunnel --config "$file" ingress validate` and test the first matching rule, including the fallback, before connecting. Project builds and previews can execute build hooks or contact remote bindings. After any approved change, verify a fresh resource read or application check and compare it to the intended state.

## Install and test

Select the Nix integrations profile, or use `pkgs.callPackage ./integrations/cloudflare {}`. In a standalone checkout use Cargo with the lockfile and install the official Cloudflare CLI separately. The Nix build embeds that CLI's path and runs the route check without authentication. The standalone build searches PATH for `cf`. Neither reads a project configuration for discovery.

```sh
cd integrations/cloudflare
cargo test --locked
cargo run --locked -- check
cargo run --locked -- find 'd1' get --json
```

Status 0 means the requested check passed. Status 1 means the search was empty, a required route changed, or identity was unverified. Status 2 means invalid arguments, missing CLI or an unreadable report. Update route expectations deliberately when changing the pinned CLI. A previous Nix generation can restore the old client, but resource state and credentials have separate recovery procedures.
