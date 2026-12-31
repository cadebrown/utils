---
name: runtime-tools
description: Choose a project toolchain, test runner or diagnostic tool for a concrete development task, including whether to add a dependency. Use environment for a missing executable or version mismatch.
---

# Select a tool by the evidence it must produce

When the setup CLI is present, try `setup tools --groups TERM` for a workflow, `setup tools --commands TERM` for a command and `setup tools --docs TERM` for the selected package’s guide and manuals. Check the effective command path inside the project. The active project can override the user profile.

Identify the target platform, the operation the user needs to repeat and the consumer of its result. Start with the nearest build instructions, task runner, lockfile, CI job and supported versions. Check the selected workspace in a monorepo. A tool available at the root may belong to a different package.

When the setup profile is present, `setup tools --versions --json` lists selected packages with declared versions. For editor integration, inspect `setup agents list languages --json` for language server candidates. Check the executable and version in the actual project context before relying on either inventory. Without the profile, use the project's own manifests and local help.

## Match the question to an observation

For terminal completion tests, use an isolated home and inert command fixtures. Inside the interactive shell, check that each command resolves to its fixture after startup files finish. Abort on a mismatch. Invoke completion without submitting a command. A temporary home alone cannot isolate macOS Keychain, app sign-ins or other operating system services. Never use a real account client as the fallback for a missing fixture.

| Question | First useful check | What it leaves open |
| --- | --- | --- |
| Will this change compile for the target? | Run the project's configured build for that target and feature set. | A host build cannot cover a different architecture. |
| Did an interface change break consumers? | Run a downstream fixture using the published entry point and inspect the output. | Unit tests inside the library can miss packaging errors. |
| Where does a request spend time? | Separate queue, I/O and active compute time in a representative run. Profile the dominant interval. | A CPU profile omits much of the time spent waiting. |
| Did a formatter change behavior? | Constrain the diff to the intended paths and rerun a behavior check. | A clean formatting check only establishes a style property. |

Use the same runtime, project wrapper and locked dependency resolution as the relevant check. Read the wrapper before running it when it can install packages, contact services or rewrite inputs. Inspect the installed tool's help for optional flags. If a command filters output, retain the real exit status and inspect the original diagnostic on failure.

## Decide whether to add anything

Compare the existing implementation and one plausible alternative on supported targets, maintenance, startup, packaging, license and the cost of removing it. For a new one-off conversion, a short script using an available runtime can suffice. For a distributed executable, test installation on a clean target with its actual runtime requirements. Preserve explicit language and tool choices. Make a missing prerequisite visible before changing the environment.

Example — A workspace already runs a TypeScript test suite through a locked script. A new test needs a temporary directory. Check the supported runtime's file APIs and existing fixture cleanup first. Adding a second runner would also require another discovery rule, CI invocation and dependency update path. If native cleanup fails on a supported platform, reproduce that failure before proposing a package.
