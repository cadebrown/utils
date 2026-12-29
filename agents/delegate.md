# Delegate a task to another client

`setup agents delegate` prepares a local command for Codex, Claude Code or Pi. It does not start a client unless `--run` is supplied. Install and authenticate the chosen client separately. A client sends the task and any accessed context to its configured provider and may retain a session locally; check its policies and your authorization first.

```sh
setup agents delegate codex --cwd "$PWD" --read-only
printf '%s\n' 'Review the current changes and report concrete findings.' | \
  setup agents delegate codex --cwd "$PWD" --read-only --run
```

Select a client-specific model with `--model`. On dispatch, the task is passed directly from standard input; the wrapper does not put it in arguments or create a transcript. Output and errors go directly to the terminal or caller. The client may itself display or save the task and its response. A successful client exit returns 0; a client failure returns 1; a CLI parsing error returns 2, and invalid runtime input or a launch error returns 3. The wrapper does not propagate the exact child exit code.

`--read-only` selects Codex's `--sandbox read-only`, which applies to model-generated shell commands; it is not a complete isolation boundary for configuration, hooks, integrations or network access. The wrapper rejects this option for Claude and Pi because their configurations and integrations can add capabilities beyond the built-in tools. Default scope uses each client's existing permissions and settings. Use an isolated environment for an untrusted project, and check the client's actual permissions before dispatch. Claude's print mode skips the workspace trust dialog. There is no automatic approval, escalation, permission bypass, background management or retry.

OpenCode is not dispatched here: its current official CLI documentation does not specify the stdin task contract, and placing the task in process arguments would expose it. Consult your installed client's help and current documentation as versions change: [Codex non-interactive mode](https://developers.openai.com/codex/noninteractive/), [Claude programmatic use](https://code.claude.com/docs/en/headless), [Pi CLI](https://github.com/earendil-works/pi/blob/main/packages/coding-agent/docs/cli.md), and [OpenCode CLI](https://opencode.ai/docs/cli/).
