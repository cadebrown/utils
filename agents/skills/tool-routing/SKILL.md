---
name: tool-routing
description: Choose an installed CLI or an authorized connector for a task. Use for tool discovery, service integrations, cloud projects, documentation, research and cases where interfaces have different abilities.
---

Honor the requested interface and the project's rules. Prefer a supported command in the active environment. Check `setup tools --commands TERM`, `setup tools --docs TERM` and `command -v NAME`. Consult `~/.config/agents/environment.md` for the selection and `setup agents list skills --find TERM` for workflows. A sandbox can have its own PATH.

Use the narrowest authorized operation. Check the target account, project, region and billing scope privately. Compare the exact operation and output format. If the CLI lacks a feature, explain the gap and use an approved connector that provides it. Never use a fallback to evade a denial. Preserve disabled connections. Keep credentials, private records and raw authentication output out of logs.

| Task | Commands to check first | What a connector can add |
| --- | --- | --- |
| Drive, Docs, Sheets, Slides, Gmail, Calendar, Chat, Tasks, People | `gwscli help`, then the operation's schema and scopes using the workspace-access skill | A missing edit, interactive approval or a connected account |
| Cloud Run, resource hierarchy, storage, BigQuery | `gcloud run`, `gcloud projects`, `gcloud resource-manager`, `gcloud storage`, `bq` | A scoped tool in a client without the SDK |
| GitHub and code search | `git`, `gh`, `rg` | Hosted code indexes, indexed repository Q&A, client review tools |
| Cloudflare | Project `cf`, `wrangler`, `cloudflared` | Operations supported only in an account API or interactive dashboard |
| Rust and Nix | `cargo metadata --locked --offline`, local rustdoc, `nix eval` on pinned inputs | Cross-version registry data, docs.rs items and channel-wide option search |
| Lean | `lake env lean File.lean`, `lean-explore` for public statements | Interactive goals, hovers and position-specific diagnostics |
| Browser | `agent-chrome` for the shared signed-in profile; project Playwright or `playwright-cli` for isolated tests | Existing tabs and authorized interactive sessions |
| Papers, models and documentation | `arxiv-search`, `pdftotext`, `hf`, local manuals and project sources | Citation graphs, Hub tools, Context7 and current vendor documentation |
| Local history and documents | `memex`, `qmd` within the authorized scope | A client's built-in search over the selected local index |
| 1Password | `op` with the user's approved account | Desktop approvals and Developer Environments |

Use `setup accounts find TERM` to discover selected providers, then `setup accounts show ID` for their scope and tools. Choose dynamically for the task. Check actual sign-in and account access before relying on a route. For local calculations keep inputs local unless the user approves a hosted service. Launch an MCP server through a compatible client. It may wait for protocol messages on stdin.

For example, inspect `gwscli drive search_files --help --show-scopes` before a Drive query. Schema discovery may use the network. If an authorized connector alone supports the requested document edit, say which edit it enables. Confirm the result in the original document. Avoid a second sign-in just to match another client's configuration.
