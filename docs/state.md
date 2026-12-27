# Settings, versions and status

Four questions are easy to confuse. Which version did the project test? Which version did the user select? What was successfully applied? What is actually running?

## An illustrative login line

```text
sample   generation 42   applied 6d ago   source a1b2c3d
         last checked 2d ago   drift unknown
```

The example is synthetic. It illustrates a proposed interface. A user can ask for more detail. Login itself should not fetch, prompt, repair, create state or delay a shell. Scripted SSH and file transfers should receive no banner.

| Evidence | Meaning | What it cannot establish |
| --- | --- | --- |
| Public release or tested version matrix | The author tested a particular combination under stated conditions | Any consumer has installed it |
| Private desired revision | A consumer selected this configuration and dependency set | Activation succeeded |
| Last successful activation | A named target passed defined checks for that generation at a time | The target has not changed since |
| Running generation or executable probe | The system answered a specific check | All software and user settings match |
| Most recent upstream check | The source was consulted at a recorded time | A stale observation is current |

## Give every setting an owner

**Declarative** settings are produced by a module or a file generator. Show the diff before applying. **Application-owned** preferences require a supported API or a narrow merge that leaves unrelated fields intact. **Manual** steps need an explanation, an observable check and a path to fix them. **Runtime** data such as sessions, state databases and caches needs its own protection or rebuild policy. Never treat it as a generic file to push across all devices.

## Proposed operations

- **Status** reads local receipts. Label a missing or inconsistent record as unknown. Detect rollback by comparing the active generation with the receipt. Age is independent of drift.
- **Check** performs only the probes and optional remote refresh the user requests. Report the source and time. A failed check preserves the previous successful observation and records the new error.
- **Plan** resolves a target, revision and dependencies, identifies manual exceptions and shows changes. A plan should never run activation code.
- **Apply** uses an explicitly selected plan. Revalidate the target, prior state and candidate identity. Record success only after activation and meaningful checks. Retain the previous known-good state when a check fails.
- **Recover** distinguishes restoring a system generation from restoring user data. An app database migration may require a separate backup even if the software itself can roll back.

A useful receipt names the target, configuration identity, dependency identity, generation if available, success time and validation results. Keep it local. A public status renderer can be tested with fixtures for no receipt, stale remote check, failed apply, changed checkout and rollback. The renderer should never announce a deployment merely because a Git checkout moved.

For NixOS, compare the effects of [build, dry-activate, test, boot and switch](https://wiki.nixos.org/wiki/Nixos-rebuild). Never promise that another platform offers the same recovery guarantees.
