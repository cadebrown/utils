---
name: cloudflare-operations
description: Discover and verify Cloudflare account, zone and service operations through the installed CLI. Use for infrastructure inventory, service configuration, permission review and deployment planning.
---

1. Check `cf-inventory check` and search locally with `cf-inventory find "dns records"` or the relevant service. Without the inventory utility use `cf cli search` with an anonymous description. Inspect the chosen command with `cf schema` and command help. Catalog presence describes tooling only.
2. For authorized account work, verify the intended profile, account, zone and environment privately. Use `setup auth verify cloudflare` or `cf auth whoami --json | cf-inventory access --json` for a limited sign-in report. A grant count cannot establish effective permissions. Keep account IDs and raw responses out of reports. Never retry a denial with a different identity.
3. For project work, use the project's selected CLI and lockfile. Prefer `cf` for typed Cloudflare projects and account operations. Preserve Wrangler workflows with Wrangler configuration. Explicitly select the target account for `cf` even in a Wrangler project. Use the cloudflare-dev skill for local development, ingress validation and bundle previews.
4. Start with the narrowest authorized read and respect pagination. Distinguish account administration, DNS and registrar operations, resource management, deployments, data queries and data mutations. Check billing and private-data exposure, including logs, AI calls and mail. For infrastructure as code, edit the owning definition and review the plan before applying a change.
5. For an authorized change, capture the rollback target first. Inspect the request with `--dry-run` where supported. Verify the actual resource and the consumer afterward. Never infer a successful release from an authenticated CLI, a dry run or an Access challenge.

Read the [official CLI guide](https://developers.cloudflare.com/cf/agents/) for command discovery. See `share/doc/cf-inventory/README.md` in the installed package for search terms across platform services.

On a headless profile, distinguish native OAuth from the explicit machine route.
Verify `setup accounts headless cloudflare`, then bind the intended account
with `CLOUDFLARE_ACCOUNT_ID` for a supported read. For an authorized job in
a trusted checkout, use `setup auth run --machine cloudflare-api -- cf …`
or the corresponding Wrangler command. Never print an authentication header
or switch identities after a denial. Login and help need no vault read.
