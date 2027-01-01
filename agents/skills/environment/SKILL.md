---
name: environment
description: Discover tools supplied by a setup-managed environment and diagnose missing commands, wrong versions, or differences between shells. Use for local tool availability and setup health. Skip routine tool use and unrelated application errors.
---

# Determine what the current process can use

Start in the context that failed. Record the command, error, working directory, platform, and whether the caller was an interactive shell, editor, service, or isolated build. Inspect only the relevant settings. Avoid dumping the environment or sharing raw machine reports.

1. Check the expected tool and version in the project's manifest or lockfile. If present, `~/.config/agents/environment.md` lists the managed package selection. A package may supply a differently named executable or several of them.
2. Check `command -v setup`. If available, use `setup tools --json` to inspect the inventory or narrow it with a filter such as `setup tools git --json`. Use `setup status --json` for local setup state and `setup doctor` for diagnostics when the mismatch warrants it. Read diagnostics and exit status as well as output. Treat missing fields or an unsupported subcommand as gaps in evidence.
3. Use `setup tools --check git` and `command -v git` inside the failing context. Compare the result with a normal login. An editor, sandbox or project shell may intentionally select a different executable. Check for aliases and shims before changing anything.
4. Report what is declared, what resolved, what ran, and the smallest correction supported by the evidence. Prefer an existing supported project entry point. For a persistent mismatch, identify where the owning configuration should change and how to verify the fix in the original context.

If the inventory or CLI is missing, continue with the available local evidence and mark the missing check. Don't install a replacement, request secrets, fetch updates, edit startup files, or activate a generation as a side effect of diagnosis. Apply only changes in the approved scope. Require explicit authorization for activation.

For an account problem, use `setup login --plan --all` offline to find the ID. Prefer the provider CLI when it covers the task. Use `setup auth verify ID` for an authorized live check. An MCP registration or a readable vault item still needs a permitted operation in the consuming client. If a check times out, check the network and keyring before asking the owner to sign in again. Keep provider prompts and one-time codes in the native flow.

On Apple silicon, compare `workstation-app-origins --all` with `workstation-mac-apps check-all` when a profile supplies those commands. The first locates duplicates and running copies. The second checks the pinned vendor versions, signatures and applicable receipts. A successful download alone says nothing about the installed bundle. Keep paths, login state and locally generated reports private.

## Example

The inventory lists Git. A terminal resolves `git` and reports a version. An editor task reports “command not found.” Inspect command resolution inside that task and compare its search path with the terminal's. If the editor cannot be inspected, leave the cause open. Installing Git again would be premature.
