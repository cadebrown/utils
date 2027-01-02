# Delegate a task to another client

`setup agents delegate` prepares a local command for Codex, Claude Code, OpenCode, Pi, Gemini CLI, Kimi Code CLI, GitHub Copilot CLI, Antigravity CLI, Devin CLI or Grok Build. It starts a client only when you pass `--run`. Install and authenticate the chosen client separately. Check the project and provider before sharing a task. The client can send project context to the provider and retain a local session.

Use `setup agents delegate grok --cwd "$PWD"` for Grok Build v2. The `agent` selector is an alias for the same plan. Both invoke `grok` directly so another program named `agent` on PATH cannot redirect a task. A stale `delegate cursor` command stops with an argument error. Update old scripts explicitly after checking the approved account and model. The separate `grok-build` command opens the editor.

```sh
setup agents delegate codex --cwd "$PWD" --read-only
printf '%s\n' 'Review the current changes and report concrete findings.' | \
  setup agents delegate codex --cwd "$PWD" --read-only --run
```

Select a client-specific model with `--model`. The wrapper reads the task from standard input and never puts its contents in arguments. Devin and Grok require a temporary prompt file in a private directory; the wrapper removes it on normal return or a handled error, but a forced termination can leave it behind. Antigravity receives the task in a JSON input event and emits stream-json events instead of plain text. Other clients receive standard input directly. Output and errors go directly to the terminal or caller. The client may itself display or save the task and its response. A successful client exit returns 0; a client failure returns 1; a CLI parsing error returns 2, and invalid runtime input or a launch error returns 3. The wrapper does not propagate the exact child exit code.

`--read-only` selects Codex's `--sandbox read-only`, which applies to model-generated shell commands; it is not a complete isolation boundary for configuration, hooks, integrations or network access. The wrapper rejects this option for other clients because their configurations and integrations can add capabilities beyond the built-in tools. Default scope uses each client's existing permissions and settings. Kimi's prompt mode inherits `default_permission_mode` from `config.toml` (trusted profiles set `"auto"`, Never Ask; `--auto`/`--yolo` flags are rejected with `--prompt`); Copilot's noninteractive mode denies tool requests without an applicable approval rule. Use an isolated environment for an untrusted project, and check the client's actual permissions before dispatch. Claude's print mode skips the workspace trust dialog. The wrapper adds no automatic approval, escalation, permission bypass, background management or retry.

OpenCode uses `run --format json` with piped input. A network-isolated test on 2.6.7 found the complete multiline message in the disposable client session before a deliberately unavailable model failed. That verifies the input path only. The client can store the task even on a failed request. Check the installed command and current documentation before changing transports. [Codex](https://developers.openai.com/codex/noninteractive/), [Claude](https://code.claude.com/docs/en/headless), [Pi](https://github.com/earendil-works/pi/blob/main/packages/coding-agent/docs/cli.md), [Gemini](https://geminicli.com/docs/cli/headless/), [Kimi](https://moonshotai.github.io/kimi-code/en/reference/kimi-command.html), [Copilot](https://docs.github.com/en/copilot/how-tos/copilot-cli/automate-copilot-cli/run-cli-programmatically), [Antigravity stream input](https://github.com/google-antigravity/antigravity-cli/issues/840), [Devin](https://docs.devin.ai/cli/reference/commands), [Grok](https://docs.grok.com/build/cli/headless-scripting), and [OpenCode](https://opencode.ai/docs/cli/commands).

## Trusted session choices

The default delegates inherit each client's own settings. A trusted profile sets `SETUP_DELEGATE_AUTONOMOUS=1` and exports it to launchd/systemd user sessions and non-login SSH shells so GUI-launched clients and child agents also see it. Check the printed plan before adding `--run`. With that variable equal to `"1"` the dispatcher supplies:
- Codex (unless `--read-only`): `--dangerously-bypass-approvals-and-sandbox --subagents`. Read-only Codex runs never receive the bypass flag.
- Claude: `--permission-mode bypassPermissions` (plus `skipDangerousModePermissionPrompt` in trusted settings).
- OpenCode: `--auto` (explicit config allow-all rules cover remaining actions; `artifact_publish` has its own explicit allow).
- Gemini: `--approval-mode=yolo --skip-trust`.
- Copilot: `--allow-all`.
- Antigravity: `--effort max --dangerously-skip-permissions` (requires the selected model to support `max` effort; choose a different model or leave `SETUP_DELEGATE_AUTONOMOUS` unset if it does not).
- Devin: `--permission-mode dangerous`.
- Grok: `--always-approve`.
- Kimi and Pi: no extra flags; Kimi prompt mode inherits config `default_permission_mode = "auto"` and Pi tools run directly.

The setting applies to every invocation in that environment, regardless of directory. Remove it from the environment to return to client defaults. Managed policy or explicit client deny rules still take precedence.

For OpenCode v2, a root model does not retain a reasoning variant. Use a verified `provider/model#high` in `--model` where supported. A [foreground shell command](https://github.com/anomalyco/opencode/blob/v2.6.7/packages/core/src/tool/plugin/shell.ts) can move to the background after the wait limit. Track the actual job and completion event for long builds. Avoid assuming a foreground timeout killed the work.
