---
name: web-delivery
description: Choose a maintainable TypeScript web stack, implement and verify an interface or prepare a release. Use for local builds and compatibility across browser and edge runtimes. Use cloudflare-dev for resource bindings.
---

# Build a reviewable web change

Use the project's lockfile, package-manager field, runtime, scripts and supported environments first. For a new content-first site, prefer strict TypeScript and Astro components with pnpm and Node LTS. Use Starlight for searchable documentation. Start with semantic HTML, responsive CSS and static output. Add a client component only where there is actual state to manage. Keep long-lived system tools in Rust and pass typed, versioned results to the page.

1. Model the task, audience and primary action. Use a short loading path and explicit empty, error, success and stale-data states. Keep controls operable by keyboard. Choose typography from the target product, with Ubuntu and Ubuntu Mono as available workstation defaults and system fallbacks.
2. Check existing scripts and package origins before running installers. In a trusted pnpm project with the corresponding scripts, use `pnpm install --frozen-lockfile` when installation is needed, then `pnpm check` and `pnpm build`. Inspect build warnings and a real production preview.
3. Verify a representative route, a deep link, keyboard navigation and a failure at desktop and phone widths. Use the project's Playwright tests or `playwright-cli`. Check focus, overflow, reduced motion, contrast, network traffic and production asset paths. Use `web-perf` to isolate a measured bottleneck.
4. For Cloudflare, inspect the existing project configuration and runtime compatibility before using `cf-cli` or `wrangler`. Keep local bindings local. Check `workers-best-practices` for runtime behavior. Retain a clear rollback target. Account login, migrations and deployment need explicit scope.

A static file that works under the dev server can still fail at a nested production path. Test it after refresh and include real screenshots with synthetic data. If a service or browser is missing, keep the local verification results and name the untested interaction.
