---
name: provider-access
description: Choose and verify an account integration or run a previously authorized headless job. Check the selected account, grant, tools, data boundaries, cost and service capabilities.
---

# Choose a working integration

Run `setup accounts find TERM` for the task, then `setup accounts show ID`. The selection describes what the owner wants. It grants no privileges. Check the right user, organization, machine, resource and current credentials before acting. Keep personal, customer and employer contexts separate. If the registry is missing, use the local tool inventory and the user's explicit instructions.

- Choose by task and capability. A native command is often the smallest repeatable option. Prefer the authorized connector when it can do something the CLI cannot, or the approved browser profile for an interactive portal. No fixed model or research-provider ranking is required. Never reroute a denied request, mix private data across providers, or start a paid job without authorization.
- `operate` allows in-scope work under the governing rules. `prepare` stops at a draft or preview. `read` permits queries and analysis only. `personal` leaves the account with the owner. Maintain specific approvals for publication, financial changes, account control, messages and destructive operations. An action policy is guidance. Enforce restrictions with provider scopes as well.
- Use `setup accounts gaps` for a local check. A menu entry, subscription, installed app or saved credential alone cannot establish access. Use `setup accounts verify ID --route ROUTE` for a selected live check. Use `setup accounts login ID --route ROUTE --plan` before a new interactive sign-in. Do not sign out a working account as a diagnostic.
- For a headless job, first use `setup auth machine status`, then verify the intended machine grant explicitly. Run `setup auth machine verify` and `setup auth verify ROUTE`. The latter checks field availability for an API item. Use a minimal provider read to establish real authorization. Deliver only the selected credential to a trusted program using `setup auth run ROUTE -- COMMAND`. Never print a credential, export a vault to the shell, forward a user's session or copy token caches between machines.
- A failed network connection, expired provider token, unavailable keyring and missing identity need different remedies. Use native OAuth or device approval when required. Preserve consent and recovery. Test in a new noninteractive session with the GUI absent before describing a service as available without a desktop. After a reboot repeat the provider read and check that the intended account and grant are unchanged.

## Choose an integration by capability

- For search and evidence, inspect available literature, web search and extraction tools. Use a narrow public query. Return primary sources and disclose incomplete coverage.
- For inference and transcription, check supported inputs, file sensitivity, destination, model, limits, data retention and cost. Prefer local execution for private media unless transfer is approved. Test using a harmless small input under the approved allowance. Pin a deployment revision and record the output format.
- For the private network, check `tailscale status` and the target device locally. Use explicit, reviewed grants for administrative work. Keep a separate recovery route and verify connectivity from a second session before ending an administrative change.
- Follow the service-specific skills shown by the registry for releases, creative software, cloud operations, home records, media, purchases or finance. Report which operation worked and what is still pending.
