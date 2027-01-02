# Research and application tools for agents

The [serviceTools group](../serviceTools.nix) supplies `arxiv-search`, a local Wolfram launcher, two local Rust adapters and two hosted MCP candidates. Importing the group leaves the network, accounts and client settings untouched. Inspect `setup agents connections` and then check the tools in the running client. A preview alone cannot establish access. Send only public queries to hosted services.

## Find papers

Run one [arXiv API](https://info.arxiv.org/help/api/user-manual.html) query at a time. [arXiv's limits](https://info.arxiv.org/help/api/tou.html) require at least three seconds between requests across your machines. The command sends one query per invocation. Coordinate concurrent jobs separately.

```sh
arxiv-search 'ti:proof AND cat:cs.LO' --limit 3
```

For an exact revision use `arxiv-search --id 1706.03762v1`. The JSON array includes each abstract URL in `id`, the title, authors, publication date and summary. An empty array means no results. Exit 1 indicates a request or feed error and exit 2 indicates invalid arguments. The command writes no files.

Without Nix, run `python3 arxiv_search.py --help` here with Python 3.10 or newer. Run `python3 -B test_arxiv_search.py` for offline checks.

## Choose the interface

| Task | Where to start |
| --- | --- |
| Rust crates and documentation | With the Rust group and a toolchain, use [`cargo search`](https://doc.rust-lang.org/cargo/commands/cargo-search.html) for discovery. Check `Cargo.lock` and open the [exact docs.rs version](https://docs.rs/about/redirections). [`cargo info NAME@VERSION`](https://doc.rust-lang.org/cargo/commands/cargo-info.html) can create a missing lockfile. Use a scratch directory for unrelated queries. |
| Lean research | The hosted [Lean Explore](https://github.com/lean-explore/lean-explore/blob/main/docs/mcp-server.md) preview supports `search_summary`. Check the result against the project's own toolchain with `lake env lean File.lean`. The local [Lean LSP route](../../../integrations/agent-services.nix) uses a separate package. |
| Wolfram | Use `wolfram` for a persistent local session, notebook operations and tests. Only choose `wolfram-cloud` for a public input you intend to share. |
| Blender | With Blender installed, run [`blender --background --factory-startup --python-exit-code 1 --python scene.py`](https://docs.blender.org/manual/en/5.1/advanced/command_line/arguments.html) with a trusted script. The [Blender Lab bridge](https://www.blender.org/lab/mcp-server/) requires a separate add-on and can run arbitrary Python. This group does not install or enable the bridge. |
| Browser automation | Use [agent-browser](https://github.com/vercel-labs/agent-browser) from the quality group or the separate [Playwright MCP](https://github.com/microsoft/playwright-mcp) route. The full workstation attaches Playwright MCP to the shared `agent-chrome` profile. Project tests still use an isolated browser. |

To withdraw these tools, remove the group from the selection and regenerate the profile. Remove any previously accepted connections in each client separately.


## Rust crate and documentation search

Both local adapters use stdio without a background listener. The module selects pinned upstream binaries and matching release documentation for Apple silicon and x86-64 Linux. No plugin installer runs. Review the proposed routes against existing registrations before adopting them.

- [cratesio-mcp](https://github.com/joshrotenberg/cratesio-mcp/tree/v0.7.0) handles crate metadata, dependencies and versions as `crates`. Specify the exact version from `Cargo.lock`.
- [rust-docs-mcp](https://github.com/snowmead/rust-docs-mcp/tree/v1.3.0) supplies `rust-docs`. Start with cached items or the public docs.rs data. Local documentation builds require a compatible nightly and may execute code from the crate. Only build trusted inputs. Keep private names and source out of remote queries.

## Local and hosted Wolfram

The `wolfram` configuration uses `wolfram-local-mcp` to start the installed Wolfram kernel over stdio. It selects the WolframLanguage toolset, suppresses the startup file and prompt, and opts out of usage reporting. The host supplies a licensed kernel and the AgentTools paclet. The wrapper does not install, update or activate either component. Arbitrary Wolfram code can read files and contact services. Review it before execution.

The macOS default looks inside the Wolfram Engine application. Linux looks up `wolfram` on PATH. For another installation set `WOLFRAM_KERNEL` to an absolute executable path in the environment used by the client. If the user base differs, check the three Wolfram base directories against the [vendor’s manual configuration](https://github.com/WolframResearch/AgentTools/blob/main/AgentSkills/References/SetUpWolframMCPServer.md#local-server-in-other-clients-manual-configuration). Use the kernel executable, not the script driver, for stdio. Check that `tools/list` includes `ReadNotebook`, `TestReport` and `WolframLanguageEvaluator`.

The independent [cloud route](https://support.wolfram.com/75237) provides stateless evaluation with a different tool set. A missing license or failed local session never triggers cloud execution through this launcher. Keep custom provider settings and long-running notebooks local. Run `sh test-wolfram.sh` here for an offline launcher test without the vendor engine.
