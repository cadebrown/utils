# Design a utility someone else can use

Start with the command a person needs and the result they should be able to verify. The package manager, language and installer come after that. Favor an existing tool when a documented invocation solves the whole problem.

## Pick the smallest suitable implementation

These are proposed defaults for new utilities. A real constraint can change the choice.

| Job | Start with | Why | Change course when |
| --- | --- | --- | --- |
| Check for prerequisites or call two existing commands | POSIX shell with explicit errors | Available before other runtimes on the target systems | Structured data, retries, parallelism or complex quoting appear |
| Transform evidence, inventory files, prototype a report | Python via [uv](https://docs.astral.sh/uv/guides/scripts/) | Readable data handling and explicit script dependencies | Startup, distribution, long-lived processes or system interfaces dominate |
| Build a durable CLI, machine-state collector or service | Rust and Cargo | A typed interface and a distributable binary without a Python or Node runtime | An existing utility or small script already solves the problem |
| Build interactive views | TypeScript and web standards | Accessible browser controls and typed data contracts | Ordinary links, search and tables are sufficient |
| Assemble packages, users, services and defaults | Nix modules and packages | Versioned composition and per-consumer evaluation | A native application owns sign-in, updates or mutable state |

Use a shell launcher only when it buys a real bootstrap path. If a shell feature requires Bash, say which version and test that version. For Python, state the minimum interpreter and declare dependencies in the script or project. For Rust, use a [Cargo workspace](https://doc.rust-lang.org/cargo/reference/workspaces.html) once multiple packages benefit from shared tests or dependencies. A second command alone does not require a framework.

## Design the interface before the implementation

Consider a hypothetical tool that compares shortcut bindings across apps.

```text
keycheck check --input example.toml
keycheck check --input example.toml --json
```

These commands illustrate an interface. No executable has shipped. A useful finding would identify the chord, both consumers and the context in which they conflict. Two apps using the same key at different times are usually fine. A global window manager intercepting a terminal shortcut is different.

- Use nouns and verbs people recognize. Include a short `--help`, a version and a working example.
- Keep data on standard output, diagnostics on standard error. If another program consumes the result, provide structured output with a documented schema version.
- Document exit codes. A valid comparison that found drift should be distinguishable from an unreadable input or failed probe.
- Printing a plan must not apply it. Separate selection of a target from permission to change it. Avoid implicit privilege escalation.
- A repeated successful apply should have nothing left to change. Preserve unrelated preferences and concurrent edits. If the observed input changed after planning, stop and replan.
- Keep credentials and private values out of examples, arguments, diagnostics, screenshots and telemetry. Show the name of a required input and where to configure it.
- Avoid requiring a network connection, an account or the original author's checkout for a local task. Document genuine external dependencies.
- Give the user a usable error and recovery step. Never report success after silently skipping the requested operation.

The [Command Line Interface Guidelines](https://clig.dev/) are a useful starting point for human-facing command design.

## Package and deliver it

1. **Direct use.** Provide a supported way to run or build the tool in a clean checkout. A standalone binary or script can work before Nix. A NixOS module naturally needs NixOS.
2. **Managed use.** Offer a package or module when the tool earns one. The package owns installation. The consumer chooses the version, target and enablement. A CLI should not silently update its own managed binary.
3. **Consumer testing.** Exercise one fresh installation, one upgrade and one rollback. Include a missing dependency, a malformed input, a noninteractive terminal and a path containing spaces where relevant. Test on each platform claimed in the release notes.
4. **Release.** Describe behavioral changes, supported platforms, artifact identity, compatibility and migration steps. A consumer may keep the last known-good version. A deployment starts only after the consumer has selected and reviewed a release.

## What accompanies the code

Keep the source, rationale, example, fixtures and focused tests discoverable together. Explain what the tool does, why an existing tool fell short, what state it reads or writes, how to recover, and when to retire a workaround. A workaround needs a reproducible failure, affected versions and a removal test. A previous installer's patch is a lead for investigation.
