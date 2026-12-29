# Check local agent clients

For package and update behavior see the [optional Kimi and Devin recipes](packages/README.md).

Run `setup agents doctor` to see which commands the shell can find, where a settings file exists and how many plugin records were visible. Use `setup agents plugins` to see identifiers and their sources. These commands never launch a client, contact a provider, install anything or change settings.

```sh
setup agents doctor
setup agents plugins --json | jq '.harnesses.codex.plugins'
```

From a checkout, try an isolated example with no installed clients. The example changes `PATH` only for the inspector and removes the disposable directory on exit.

```sh
cargo build --locked -p setup
(
  set -eu
  home=$(mktemp -d)
  trap 'rm -rf "$home"' EXIT
  mkdir "$home/.claude"
  printf '%s\n' '{"enabledPlugins":{"review@sample":false}}' > "$home/.claude/settings.json"
  PATH="$home" target/debug/setup agents plugins --home "$home"
)
```

The Claude Code row shows a missing command, a present configuration and one plugin disabled in settings. A declaration can outlive an installation. Confirm effective permissions, workspace overrides, sign-in and running plugins in the client.

## Read the report

- **Commands** use the current process's `PATH`, even with `--home`. Repeated references to the same executable count once. Zed and Antigravity recognize both distribution and vendor command names. When different files have the same command name, check `type -a` for that name before choosing one. The [Grok Build package](https://github.com/NixOS/nixpkgs/blob/dc6ea0273c338051f4e9a3cbfc6f6525e1a04aa0/pkgs/by-name/gr/grok-build/package.nix) and Cursor CLI can both supply `agent`. The inspector compares that alias with each primary executable. An alias alone leaves ownership unverified.
- **Config** checks the presence of a regular file at any listed default location. **MCP file** checks separate files only. `unlisted` includes clients that use inline settings, a launch argument or a profile-dependent location. A file can exist without containing a usable configuration. The inspector never extracts MCP server values.
- **Plugins** counts distinct records by identifier, source and saved flag. A zero means at least one source was readable and supplied no reportable records. `absent` means no listed source was found. `unsupported` means there is no offline reader. `unreadable` flags a failed source. The report discards partial records from that source and retains results from independent sources.
- **Privacy** depends on which command you run. Doctor omits IDs. Plugins reports bounded names that can reveal installed software or private package names. Review that output before sharing. Neither command prints config bodies, file paths, URLs, hook commands, credentials or raw parser errors. Local path declarations, Git sources, unsafe names, nested symlinks and Copilot direct-source IDs count as withheld. Registry input and individual files are limited to 1 MiB. Each client has a budget of 500 records or directory entries.

## Coverage

The [registry](registry.json) lists home-relative locations. It covers default user directories on macOS and Linux. It skips project trees, arbitrary search paths, account services, shell functions and custom data roots. Point `--home` at another home, or pass a trusted JSON registry with `--registry` for a different layout. Paths cannot traverse above the specified home. A top-level client file resolving outside home is reported as unreadable.

| Client | Evidence inspected |
| --- | --- |
| [Codex](https://developers.openai.com/plugins/build/plugins) and [Claude Code](https://code.claude.com/docs/en/plugins/install) | User plugin declarations and explicit enabled flags. The scan skips marketplace caches and project policy. |
| [OpenCode](https://opencode.ai/docs/plugins/) | Both `plugin` and `plugins` declarations in JSON or JSONC, plus immediate local extension files and package markers. Selector strings describe preferences and may overlap. |
| [Pi](https://github.com/earendil-works/pi/blob/main/packages/coding-agent/docs/packages.md) | npm package declarations and [local extension candidates](https://github.com/earendil-works/pi/blob/main/packages/coding-agent/docs/extensions.md). A package marker alone cannot prove that it exports extensions. |
| [VS Code](https://code.visualstudio.com/docs/configure/settings), Cursor and Antigravity editors | Default `extensions.json` indexes, independent of editor settings. Other profiles and synchronized state can differ. |
| [Cursor editor and CLI](https://docs.grok.com/build/agents-window/plugins), [Antigravity editor and CLI](https://antigravity.google/docs/plugins/?tab=cli) and [Grok Build](https://docs.grok.com/build/features/skills-plugins-marketplaces) | Immediate local plugin folders with recognized manifest markers. Editor and CLI rows can share one source. Marketplace imports and remote workers have separate state. |
| [Gemini CLI](https://geminicli.com/docs/extensions/reference/) and [Zed](https://zed.dev/docs/extensions/installing-extensions) | Gemini extension manifest markers and Zed installed extension directories. |
| [Kimi Code](https://github.com/MoonshotAI/kimi-code/blob/main/packages/agent-core-v2/src/features/plugin/app/store.ts) | Version 1 installation records with enabled flags, plus [legacy plugin manifests](https://moonshotai.github.io/kimi-cli/en/customization/plugins.html). |
| [Copilot CLI](https://docs.github.com/en/copilot/reference/copilot-cli-reference/cli-plugin-reference) | Marketplace installation folders. Direct installation names are withheld because they encode source identities. |
| [Devin](https://docs.devin.ai/cli/extensibility/plugins/overview) | Command, user settings and separate MCP file only. Inspect local and account-managed plugins using Devin's own controls. |

## Automation and compatibility

Both commands accept `--json`. Schema version 1 places rows under `harnesses`, keyed by registry name. Each row has `command`, `commandPresent`, `aliases`, `shadowed`, `config`, `mcpConfig` and `plugins`. The plugin summary includes `status`, `count`, `withheld` and any `errors`. Only the plugins command adds `entries`. An entry carries `id`, `source` and `enabled`. A null flag means the source gave no explicit preference.

Exit 0 means the scan completed without a finding. Optional clients and absent files are normal. Exit 1 returns a usable report with a conflict or failed probe. Exit 2 indicates invalid arguments. Exit 3 indicates unusable input or an output error.

The Nix module accepts `packageNames` and a custom `registry`. It installs the registry under `~/.config/agents/harnesses.json` and provides `harness-inspect` for scripts using the previous JSON layout. The Rust commands embed the stock registry. Pass `--registry "$HOME/.config/agents/harnesses.json"` to use a customized profile directly. The compatibility wrapper uses the profile registry and retains the old in-band failure convention. It drops optional scalar settings fields and requires the Rust binary. To exercise it from a checkout, run `SETUP_BIN=target/debug/setup python3 harnesses/harness_inspect.py --registry harnesses/registry.json`.

Run `cargo nextest run --locked -p setup --test harness` for isolated format, alias, safety and failure tests. A registry describes expected locations. It does not select or install clients. Check the publisher's licensing and account requirements before adding packages.
