# Client instructions and MCP previews

Pass one `servers` selection to the [renderer](adapters.nix) to produce separate previews for each client. The module writes no live MCP configuration, changes no permission and starts no server. A client can start a process or contact a service as soon as you load a preview.

## Inspect a route

From the repository root, preview a command and a remote server. The example needs no client installation, account or token.

```sh
nix eval --impure --json --expr '
  (import ./agents {
    pkgs = {};
    packageNames = [];
    servers = {
      index = { command = "sample-index"; args = [ "--stdio" ]; };
      docs = { url = "https://example.org/mcp"; bearerTokenEnvVar = "DOCS_TOKEN"; };
    };
  }).files
' | jq '(.[".config/agents/clients.json"] | fromjson) as $clients
        | {pi: $clients["pi-coding-agent"], zed: $clients.zed,
           piPreview: (.[$clients["pi-coding-agent"].mcp] | fromjson)}'
```

The Pi preview contains both servers and a literal `Bearer ${DOCS_TOKEN}` reference. The Zed preview contains only `index`. Its route reports `partial` and explains the missing `docs` entry in `omitted`. Review these omissions before adopting any preview. A `preview` status means every selected entry was rendered. It says nothing about installation, connectivity or approval.

After selecting files, use `jq '.opencode' ~/.config/agents/clients.json` to see the instruction source, its scope, the preview path in `mcp` and the intended merge destination in `target`. Paths are relative to home unless the target names a client command. Previews live under `~/.config/setup/desired/`.

## Choose the destination

| Client | User instructions or project template | MCP preview and destination |
| --- | --- | --- |
| [Codex](https://developers.openai.com/codex/mcp/) | `~/.codex/AGENTS.md` | `codex.toml` → merge selected tables into `~/.codex/config.toml`. The preview also contains preferences. |
| [Claude Code](https://code.claude.com/docs/en/mcp) | `~/.claude/CLAUDE.md` | `claude-mcp.json` → add missing servers with `setup login claude-mcp`, or pass the path to `claude --mcp-config` in a trusted workspace. |
| [Grok Build editor](https://docs.grok.com/build/agents-window/mcp) | Project template `cursor/AGENTS.md`. Check [rule discovery](https://docs.grok.com/build/agents-window/rules) before relying on the separately rendered home rule. | `cursor-mcp.json` → `~/.cursor/mcp.json`. Hosted agents use separate settings. |
| [OpenCode](https://opencode.ai/docs/mcp-servers/) | `~/.config/opencode/AGENTS.md` | `opencode-mcp.json` → `~/.config/opencode/opencode.json`. Set `opencodeMajor = 1;` for `mcp.<name>`. The default 2 uses `mcp.servers.<name>`. |
| [Pi](https://github.com/earendil-works/pi/blob/main/packages/coding-agent/docs/mcp.md) | `~/.pi/agent/AGENTS.md` | `pi-mcp.json` → `~/.pi/agent/mcp.json` on versions with built-in MCP. An extension can replace it. |
| [Copilot in VS Code](https://code.visualstudio.com/docs/agents/reference/mcp-configuration) | [Project template](https://code.visualstudio.com/docs/agent-customization/custom-instructions) `vscode/.github/copilot-instructions.md` | `vscode-mcp.json` → the active profile’s `MCP: Open User Configuration` command, or a reviewed workspace `.vscode/mcp.json`. |
| [GitHub Copilot CLI](https://docs.github.com/en/copilot/reference/copilot-cli-reference/cli-config-dir-reference) | `~/.copilot/copilot-instructions.md` | `copilot-mcp.json` → `~/.copilot/mcp-config.json`. The CLI and VS Code use different top-level keys and variable syntax. |
| [Gemini CLI](https://geminicli.com/docs/tools/mcp-server/) | `~/.gemini/GEMINI.md` | `gemini-mcp.json` → `~/.gemini/settings.json`. Streamable HTTP uses `httpUrl`. |
| [Antigravity IDE and CLI](https://antigravity.google/docs/mcp/) | Both read [global rules](https://antigravity.google/docs/rules/) from `~/.gemini/GEMINI.md`. | `antigravity-mcp.json` → `~/.gemini/config/mcp_config.json` once. Streamable HTTP uses `serverUrl`. |
| [Zed Agent](https://zed.dev/docs/ai/mcp) | [Personal instructions](https://zed.dev/docs/ai/instructions) in `~/.config/zed/AGENTS.md` | `zed-mcp.json` → `context_servers` in `~/.config/zed/settings.json`. Check external agents separately. |
| [Kimi Code](https://moonshotai.github.io/kimi-code/en/customization/mcp) | [User instructions](https://moonshotai.github.io/kimi-code/en/customization/agents.html) in `~/.kimi-code/AGENTS.md` | `kimi-mcp.json` → `~/.kimi-code/mcp.json`. Check `KIMI_CODE_HOME` and legacy `.kimi` installations first. |
| [Devin CLI](https://docs.devin.ai/cli/extensibility/mcp/configuration) | [Global rules](https://docs.devin.ai/cli/extensibility/rules) in `~/.config/devin/AGENTS.md` | `devin-mcp.json` → `~/.config/devin/mcp_config.json`. Check imports and project overrides. This covers the local CLI. |
| [Grok Build terminal](https://docs.grok.com/build/features/mcp-servers) | [Global rules](https://docs.grok.com/build/features/project-rules) in `~/.grok/AGENTS.md` | `grok-mcp.toml` → `~/.grok/config.toml`. Check for imported `.cursor` servers before adding duplicates. |

Project templates are under `~/.config/setup/templates/` and have no effect there. Merge relevant lines into an existing project file only with the repository’s permission. Remove personal context, local paths and user-specific commit policy before sharing. Avoid repeating instructions that the client already loads. Role descriptions in guidance do not register tools or subagents.

## Credentials and recovery

Keep secrets out of Nix inputs, including paths, URLs and argument strings. The renderer preserves variable names. The client must have those variables when it starts. Graphical apps may see a different environment from a shell.

### Share a CLI sign-in

Select `cliAuth` for an exact provider and URL in [the route table](../integrations/cli-auth.nix). The profile supports GitHub, Google Cloud, Google Workspace and Hugging Face. A display alias may point to the registered endpoint. Names reserved for other services are rejected.

1. Check the provider account on the current machine. Run `setup agents mcp-auth` to check whether each provider can supply authorization. It prints only status. It cannot establish permission to read a specific resource.
2. Inspect `setup agents connections` and compare with the active client. Keep disabled entries and customized headers until reviewed. For VS Code use the active profile’s **MCP: Open User Configuration**. Claude Code can use the generated file explicitly. Codex uses the settings merge.
3. Confirm that the client can launch the managed `setup` CLI and the provider commands. Reconnect and perform a permitted read. Keep the previous file for rollback.

[Claude Code](https://code.claude.com/docs/en/mcp#use-dynamic-headers-for-custom-authentication), [Codex](https://learn.chatgpt.com/docs/extend/mcp#streamable-http-servers) and [Grok](https://docs.grok.com/build/features/mcp-servers) call `setup agents mcp-header` through a client pipe. Other adapters invoke `setup agents mcp-proxy` with a canonical server name. Both paths use the selected machine’s existing sign-in. Google Cloud uses the active CLI identity without adding a quota-project header. Workspace uses the CLI's saved OAuth grant and asks the CLI to renew it near expiry. No bearer value belongs in generated files.

The proxy handles serial JSON-RPC requests, JSON replies and streamed notifications followed by a reply. It stops after the matching reply. It declines redirects and does not replay tool calls after an authorization failure. Bidirectional server requests require a native transport. Cloudflare uses separate client approval and 1Password uses its desktop application.

### Adapter exceptions

- Antigravity and Zed previews omit commands with required `envVars` and endpoints with a `bearerTokenEnvVar`. The documented settings formats do not establish a portable reference for these values. Configure those servers separately with the client’s supported authentication flow.
- Kimi Code supports `bearerTokenEnvVar` directly. A command needing `envVars` is omitted until its runtime binding is verified.
- Pi treats names differing only in `-` and `_` as identical. The renderer omits every member of a conflicting set. Rename the servers in the source selection.

Review the previous and proposed entries side by side. Preserve unrelated fields, comments and credentials. An empty preview gives no instruction to remove existing servers. Back up the original file locally before merging, then restart the client and inspect its server list. To undo, restore that backup and restart, or omit the one-session configuration flag. Restore the previous managed generation for guidance files.

## Verification

Run `python3 agents/test_adapters.py` with Python 3.11+ and Nix. It checks registry coverage, JSON and TOML shapes, version-specific output, rejected inputs, omissions and deterministic rendering.

The optional `--clients` test requires OpenCode, Pi and Gemini CLI. It starts synthetic stdio and loopback HTTP servers in a temporary home and checks the command arguments, environment and bearer header. Gemini needs a marker trusting just the empty fixture workspace in the temporary home. The test submits no model prompt. It exercises local MCP discovery. It cannot confirm hosted behavior, instruction inclusion, provider access or account policy.
