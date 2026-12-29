# utils

A shared developer environment for Apple Silicon macOS and x86-64 Linux. Start with a single command, take an individual capability or compose a workstation through Nix. This project is under development. No private checkout or credentials are required for the local examples.

## Start without Nix

With stable Rust installed, run the following from this directory.

```sh
cargo run --locked -- motd
cargo run --locked -- tui
cargo run --locked -- status --json
```

[CLI guide](tools/setup/README.md) · [Merge user settings](tools/setup/merge.md) · [Start a private setup](templates/setup/README.md) · [Rust language project](templates/rust/README.md)

![Interactive terminal showing sample hardware and CPU history](docs/review/tui.png)

## Review a change

Run `just review` for a change map, `just pr-draft` for a Markdown draft and `just pr-check path/to/body.md` to check it. These commands stay local. See the [review guide](docs/review.md) for the automatic checks and a worked example.

## Desktop shortcuts

Run `just keys "workspace 7"` to compare macOS and Linux. Export a searchable offline reference with `just keys --html > keys.html`. See [desktop configuration](desktop/README.md) for overrides and validation.

## Choose capabilities

| Area | What it provides |
| --- | --- |
| [Agent review](docs/agents.md), [client configuration](agents/README.md) and [client inventory](harnesses/README.md) | Shared instructions, skills, roles, client files and MCP configuration |
| [Development](development/README.md) | Toolchains, language servers, scientific Python, Lean, LLVM and accelerators |
| [Desktop](desktop/README.md), [editors](editors/README.md) and [monitoring](monitoring/README.md) | Scrolling window layouts, application settings and btop |
| [Shells](shell/README.md), [Git](git/README.md) and [remote sessions](remote/README.md) | Fish, Bash, Zsh, development commands and resumable sessions |
| [Integrations](integrations/README.md) | Workspace, Cloudflare and local history search |
| [Media](media/README.md), [data](data/README.md) and [containers](containers/README.md) | Rendering, documents, analytics and isolated development |

Read [the composition guide](docs/profile.md) for evaluation and overrides. Run `just check` for local validation and `just evaluate` for the two-platform flake check. See [the handbook](docs/SUMMARY.md) for design choices and [AGENTS.md](AGENTS.md) for contribution guidance.
