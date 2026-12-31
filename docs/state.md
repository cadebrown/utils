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

## Compare a checkout with the active inventory

Plain `setup status` and `setup motd` never look for a Git checkout. To compare
one, supply its root explicitly. A linked worktree works too.

```sh
setup status --repo .
setup status --repo . --json
```

In this example the parent commit matches the inventory, but the checked-out
child has moved ahead or sideways from the pinned commit.

```text
CHECKOUT  111111111111  ·  inventory matches
UTILS     pin 222222222222  ·  HEAD 333333333333  ·  differs
STAGED    setup no  ·  utils no  ·  unstaged and untracked files unchecked
```

| JSON field | Comparison |
| --- | --- |
| `runningMatchesProfile` | Running Nix system and selected system profile |
| `checkout.matchesInventory` | Parent `head` and the full revision in the local inventory |
| `checkout.utilsMatchesPin` | Child `utilsHead` and the `utilsPin` recorded by the parent commit |
| `checkout.stagedChanges` and `checkout.utilsStagedChanges` | Each index and its own commit |

Only `--repo` adds `checkout`. Unavailable evidence is `null`. A missing child
leaves the committed pin visible. A different revision is a normal result.
An invalid root or unreadable parent commit returns an error.

The comparison requires a standalone Git on an absolute PATH entry outside
the checkout with [lazy fetching disabled](https://git-scm.com/docs/git#Documentation/git.txt---no-lazy-fetch).
It never initializes a submodule, contacts a remote or refreshes the index.
It disables hooks and filesystem monitoring. The
[cached comparison](https://git-scm.com/docs/git-diff-index#Documentation/git-diff-index.txt---cached)
avoids working-file filters. A false staged flag still allows unstaged edits
and untracked files. Inspect those separately in a trusted checkout.

## Give every setting an owner

**Declarative** settings are produced by a module or a file generator. Show the diff before applying. **Application-owned** preferences require a supported API or a narrow merge that leaves unrelated fields intact. **Manual** steps need an explanation, an observable check and a path to fix them. **Runtime** data such as sessions, state databases and caches needs its own protection or rebuild policy. Never treat it as a generic file to push across all devices.

## Rebuild from an empty home

A successful diff checks only declared settings. An editor can agree on every declared key and still depend on a previous installation. Run these separate checks before adopting a new profile.

```sh
setup tools --settings --group editors
setup tools --settings --from ./package-settings.json --json
setup settings audit --app vscode --app cursor
setup settings audit --from ./candidate --app vscode --json
setup settings diff --app vscode
```

The first command reads `package-settings.json` under the setup configuration directory. The manifest covers selected packages and lists declaration names. Files are intended for Home Manager. Templates need a separate comparison or import. Native domains can cover just a single preference such as an update flag. Environment entries are variable names. Integrations and manual steps do not count as settings writers. A package without a recorded binding may be a stateless tool, a project dependency or a gap in this index. Inspect its actual consumer.

The audit reads selected local files and compares them with templates. For a staged check, point `--from` at the directory containing `templates`. Choose Antigravity or Claude Desktop explicitly. A report with two matches and three local-only values means that only two declarations are represented in the template. Arrays are single settings. For a complete script, the file is one unit. Additional LinearMouse device rules are counted separately. The audit returns 1 for review or missing input. It never adopts an unknown key, writes a value or reads a rollback receipt.

Classify the difference before editing. Portable behavior belongs with the capability. Keep a display or input device choice with its owner. Put build flags in the project and account approvals with the provider. Test the result in a disposable home and repeat the comparison. Check the running app separately.

## Accept a reviewed editor conflict

Close the editor. Compare the installed template to the user file privately
and decide which value to keep. Ordinary apply stops on conflicts.
Use `--review` for exactly one of `vscode`, `cursor`, `antigravity` or `zed`.

```sh
setup settings diff --app vscode --review
```

For example, a local font size of 12 and a new template value of 14 can
produce these lines. The example shortens the fingerprint.

```text
review: vscode-settings.json:/editor.fontSize:8fa1…
vscode-settings.json: conflict editor.fontSize
```

To choose 14, copy the whole token after `review: ` into the command.
Keep the quotes around paths containing square brackets.

```sh
setup settings apply --app vscode --accept-reviewed 'vscode-settings.json:/editor.fontSize:8fa1…'
setup settings diff --app vscode
```

Repeat `--accept-reviewed` for each approved conflict in the same invocation.
Other conflicts block the entire operation, including ordinary additions.
Each token covers one template and one exact path. A literal `editor.fontSize`
is different from `editor/fontSize`. The fingerprint binds the home,
destination, baseline, current document and template. Even a comment edit
requires a fresh preview. A staged `--from` preview works only once the same
template is installed. A token never approves another file or a later change.

Only existing simple leaf values and the `cmake.configureArgs` string list
support this override. Resolve deletions, objects and other arrays by hand.
Keep `cmake.configureEnvironment` outside managed templates. Inspect any
proposed argument list for private values before accepting it.

The private rollback record stores the edited JSONC fragments, including
previously accepted values, together with file fingerprints. Unrelated
editor fields stay out of new records. Previous versions could store entire
files. Keep old records private. Use `setup settings rollback` before the next
successful change if you need to reverse this application. Later edits
block rollback.

## Override one choice

Use normal Nix attrsets for nonsecret configuration. Apply portable settings first and add context, user and host choices in that order. Recursive updates preserve sibling attributes. Lists and scalars are replaced as a unit. This example assumes a full workstation with shell, editor and native packages selected.

```nix
let
  shared = utils.lib.workstationDefaults {};
  context = {
    packageSettings.bat.files.".config/bat/config" = "--paging=auto\n";
    packageSettings.less.environment.LESS = "-R";
  };
  user.options.editors.sharedSettings."editor.fontSize" = 15;
  host.options.editors.settingsByEditor.cursor."editor.fontSize" = 17;
  choices = pkgs.lib.foldl' pkgs.lib.recursiveUpdate {} [
    shared context user host
  ];
in utils.lib.mkProfile (pkgs.lib.recursiveUpdate {
  inherit pkgs;
  options.editors.workstation = true;
} choices)
```

Use `packageSettings.<package>.files` only for plain text owned by the profile. Render JSON from Nix with `builtins.toJSON`. Use `environment` for session variables and `manual` for a list of short instructions. Each package key must be selected. A duplicate path, nested file collision or duplicate variable fails evaluation. Keep live application databases, shell startup files, credentials and existing editable targets with their dedicated owners. Nix outputs can be read by other users. Never put secret values in this layer.

On a Mac using `reviewUserDefaults`, set `reviewedPreferences."<domain>"."<key>"` to override a single native proposal. Inspect the native diff before accepting it. The comparison in `desktop/macos/power` can also check a captured AC and battery report without writing preferences.

## Proposed operations

- **Status** reads local receipts. Label a missing or inconsistent record as unknown. Detect rollback by comparing the active generation with the receipt. Age is independent of drift.
- **Check** performs only the probes and optional remote refresh the user requests. Report the source and time. A failed check preserves the previous successful observation and records the new error.
- **Plan** resolves a target, revision and dependencies, identifies manual exceptions and shows changes. A plan should never run activation code.
- **Apply** uses an explicitly selected plan. Revalidate the target, prior state and candidate identity. Record success only after activation and meaningful checks. Retain the previous known-good state when a check fails.
- **Recover** distinguishes restoring a system generation from restoring user data. An app database migration may require a separate backup even if the software itself can roll back.

A useful receipt names the target, configuration identity, dependency identity, generation if available, success time and validation results. Keep it local. A public status renderer can be tested with fixtures for no receipt, stale remote check, failed apply, changed checkout and rollback. The renderer should never announce a deployment merely because a Git checkout moved.

For NixOS, compare the effects of [build, dry-activate, test, boot and switch](https://wiki.nixos.org/wiki/Nixos-rebuild). Never promise that another platform offers the same recovery guarantees.
