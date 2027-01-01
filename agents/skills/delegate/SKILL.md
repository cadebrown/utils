---
name: delegate
description: Split work among authorized agents or another coding client and integrate their results. Use for parallel investigation, bounded implementation, or independent checks. For a written transfer use handoff.
---

# Divide the work where the results can be checked

Identify what can start independently. If the second task needs the first task's answer, settle that interface before starting both. Keep a small, predictable operation local. Give each contested decision and each writable path one owner, including generated files, shared fixtures, lockfiles and work logs.

## Choose an execution path

Check which roles, tools, directory, approval limits and model settings are actually available. Prefer a native role that can complete the assignment. A separate client can have different permissions, project instructions, provider access and costs. Use another client only when authorized for the material and the requested model. Confirm its effective restrictions before sharing inputs. If a required boundary cannot be enforced, keep the work in the current context or use an approved isolated copy. Never use another client to evade a restriction.

For a fresh investigation, give the question and evidence without a proposed answer. For an implementation, name the contract and exclusions. Include the working directory, relevant revision, exact inputs, allowed writes, output destination and acceptance checks. Ask for a concise result and locations for the underlying evidence. Respect the available depth and concurrency limits. Do not assume a child can delegate.

## Preview a separate client

If the setup CLI is available, `setup agents list roles --json` shows the declared roles. Check the active client for actual support. For an authorized cross-client review, inspect the command in the intended checkout without submitting a task.

```sh
setup agents delegate codex --cwd "$PWD" --read-only
```

This preview leaves standard input unread. To dispatch, add `--run` and pipe the approved brief on standard input. OpenCode returns JSON events. Devin and Grok use a private temporary prompt file, removed on normal return or handled errors; forced termination can leave it behind. Antigravity outputs stream-json events. The receiving client can use its configured provider and retain local records. The Codex read-only sandbox limits shell actions. Inspect hooks and connected tools separately. The wrapper rejects `--read-only` for other clients. Kimi prompt mode automatically permits regular file operations and shell commands subject to configured deny rules; Copilot's noninteractive permissions may deny unapproved tools. If the restriction matters, preserve it.

## Integrate once

Keep track of the assignment, job or session handle and last verifiable result. Reconcile active work before reassigning a timed-out task. Collect each outcome, including incomplete runs. Check the actual artifacts, resolve contradictory findings against the same revision and run the test that crosses the boundary. A worker's status message alone cannot establish success.

For example, an importer must preserve leading zeros. One agent can own the parser and its unit tests while a second inspects existing reports for numeric coercion without edits. The parent checks both findings by importing `007`, opening the report and checking the exported value. If only one client is available, run those steps in sequence and describe the check as self-review.

Check the printed arguments and inherited permission settings before dispatch. A trusted profile may add automatic approval for OpenCode or Gemini. Use `setup agents delegate grok --cwd "$PWD"` to preview a Grok Build v2 terminal task. The `agent` selector also invokes `grok` directly. Replace old `delegate cursor` requests only after confirming the intended account. The `grok-build` command opens the editor. Keep private context inside the approved provider and project boundary.
