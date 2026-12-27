---
name: cloudflare-dev
description: Build and validate Cloudflare Workers, resource bindings and local Tunnel ingress with cf, Wrangler and cloudflared. Use for Cloudflare project work and preflight checks, not generic web debugging.
---

Inspect package scripts, lockfiles, config and the selected environment. Prefer the project's pinned command and check its version. For `cloudflare.config.ts` use `cf` (also `cloudflare`). For `wrangler.jsonc` or `wrangler.toml` use Wrangler. Preserve existing toolchains. If a command is absent, identify the missing dependency before changing the project.

1. Review build hooks and bindings first. A local dev server can still call a live database, queue or external URL. Check `remote`, `dev.remote`, environment overrides and products without local simulation. Substitute disposable resources or mocks for offline tests.
2. Run the project's checks. In a configured project, use `cf deploy --dry-run` or `wrangler deploy --dry-run` to inspect the bundle without publishing. Exercise the local dev server on a representative route and an error case. Stop the instance you started.
3. For a local tunnel config, run `cloudflared tunnel --config "$file" ingress validate` and `cloudflared tunnel --config "$file" ingress rule https://app.example.invalid` with the intended URL. Check the first match and an unmatched hostname. This tests routing rules only.
4. Distinguish local results from a remote preview, a tunnel connection and a production release. For an authorized remote change, verify the account, zone, environment, resource and rollback target before acting. Check the resulting version and intended route afterward. A sign-in challenge alone cannot establish application health.

See [binding support](https://developers.cloudflare.com/workers/local-development/bindings-per-env/) for product-specific limits. Hosted API access can change real account resources and is unnecessary for local bundle checks.
