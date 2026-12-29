# Agent completion events

The workstation profile leaves completion recording and desktop notifications off by default.
Choose one or both in `options.agents.events = { record = true; notify = true; };`.
The profile renders a Codex hook file and adds one `Stop` group to the desired Claude settings.
It also supplies a standalone Claude fragment for an isolated `claude --settings <fragment>` test.
Use one registration per client. Multiple copies count the same event more than once.

Review `setup agents diff` before an explicitly authorized `setup agents apply`.
An existing, different Stop array blocks the merge. Inspect it in the owning client, decide which
behavior to retain and reconcile it before applying. Other event groups remain independent.
Codex requires a separate trust decision with `/hooks`. Verify the hook environment can find
`setup`. Custom client homes need a separate location review before adoption.

Remove the events option and regenerate the profile to disable recording and notifications.
The resulting empty Codex preview retires the previously managed group on the next reviewed
merge. Claude removes its managed group from desired settings. This leaves accumulated counts
and unrelated hooks alone. Removing the entire profile skips future merges.

`setup agents event codex|claude [--record] [--notify]` reads at most 1 MiB of
hook JSON from stdin and accepts `hook_event_name: "Stop"` only. It sends an
empty JSON object to stdout, with no input fields copied. With `--record`, it
keeps only completion counts by client and UTC day (integer days since the Unix
epoch) at `~/.local/state/setup/agent-events.json`; it retains at most 90 days
on recording. The file is local and contains no transcript, identity, path,
tokens or cost data. `setup agents usage` and `setup agents usage --json` read
only this aggregate; an empty report does not mean no agent work occurred.
Delete the aggregate to reset it. Counts represent Stop events, including repeated
Stop events, not sessions, requests, token consumption or billing. Existing
invalid or oversized state causes an error rather than being silently discarded.
A crash during an update can damage the aggregate; errors are surfaced.

With `--notify`, macOS runs `osascript` and Linux runs `notify-send` with fixed
text; the desktop, command and its permissions must be available. A notification
failure is reported. This module makes no network requests. Hooks run in the
client's environment, which can differ from an interactive shell. Recording may
succeed before a later notification failure; retrying can increment the count.

Native schemas, configuration and behavior are described in the [Codex hooks
reference](https://developers.openai.com/codex/hooks/) and [Claude Code hooks
reference](https://code.claude.com/docs/en/hooks), with Claude's settings
precedence and `--settings` in its [settings documentation](https://code.claude.com/docs/en/settings).
