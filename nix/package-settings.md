# Who owns a package's settings?

Start with `setup tools --settings --json` for the exact file, template,
variable and native domain names. The companion
`~/.config/setup/package-ownership.json` groups the same selection by the
strongest available evidence. Both reports omit actual preference values.

```sh
report="$HOME/.config/setup/package-ownership.json"
jq '.counts, .explain' "$report"
jq -r '. as $r | .packages | to_entries[] |
  [.key, .value, $r.reasons[.key]] | @tsv' "$report"
jq -r '.packages | to_entries[] | select(.value == "review") | .key' "$report"
setup tools --settings cmake
setup tools --settings 'language server route'
```

For an older build, run the classifier from the utils checkout. This
uses the settings manifest already installed on the machine.

```sh
nix eval --offline --impure --json --expr '
  import ./nix/package-settings-ownership.nix {
    manifest = builtins.fromJSON (builtins.readFile
      (builtins.getEnv "HOME" + "/.config/setup/package-settings.json"));
  }' | jq '.counts'
```

## Interpret the counts

Each package contributes to exactly one category. Check the original
manifest for additional evidence. A declared file and a manual approval
can both be relevant to one package.

| Category | How to interpret it |
| --- | --- |
| `declared` | At least one selected file, template, variable or native domain. Check the active generation and compare writable settings separately. |
| `integration` | An integration such as a shell feature, browser module or language server route. Verify the consuming client actually loads it. |
| `manual` | A first-use or verification step. A sign-in instruction cannot establish that the account works. |
| `library` | A library, supporting runtime, font or data package. Verify the consuming build, font menu or viewer. |
| `command` | Prefer invocation flags for this utility. No global preference is implied. |
| `project` | Look first in the repository for compiler choices, locks, presets and policy. |
| `native` | Review the platform or vendor's own controls. Identify the installer and version independently. |
| `review` | No policy selected yet. Check other owners, including host modules and wrappers, before choosing a preset. |

The first three categories come from evidence, in that order. The next
four are explicit policy choices for exact package names. Unknown packages
default to review. A package with a manual step or an integration alone still
counts as `withoutBindings` in the stable CLI report. No category proves that
an app is running or that the active PATH selected the expected executable.

## Read an ownership decision

The [policy](package-settings-ownership.nix) matches exact package names.
Each selected package has an entry in `reasons`. Shared reasons group tools
that rely on the same owner. A new versioned package name starts in
`review` even if a nearby version already has a policy. The reason for an
explicitly overridden package follows the override. Older reports may
contain only the general `explain` entries.

| Example | What to verify |
| --- | --- |
| `workerd-from-wrangler` | The project uses the runtime selected with its tooling. The presence of an executable does not require a separate user file. |
| `perfetto.tools` | Choose trace inputs and outputs per invocation. Nothing should start a persistent recorder. |
| `python3` | Keep the base interpreter available. Respect the project environment and lockfile before choosing dependencies. |
| `CopyQ` | Check the desktop session, clipboard owner and retention behavior after login. A policy label cannot verify the live contents. |
| `kubectl` or `awscli2` | Read `setup tools --settings kubectl` or `setup tools --settings awscli2`. Check the intended target before using a provider. Never put account credentials in a setting. |

A manual step describes the boundary for an operation that needs human
input. Keep unauthenticated and local work available. In particular, a
diagram can render locally without authorizing access to a hosted workspace.
Existing templates or managed settings take priority over these notes.
Evaluating a policy against a previous manifest cannot add new manual steps
to it. Render the updated profile to include the new [bindings](settings-bindings.nix).

## Override a choice

To record a policy for an unbound package, supply a selected package name in
the profile. Use `review`, `library`, `command`, `project` or `native`. An override
cannot suppress direct evidence or manufacture a managed setting.

```nix
{
  packageSettings.jq.ownership = "project";
  packageSettings.wrangler.ownership = "review";
}
```

When an entire user file can safely belong to the profile, the optional
[Gradle preset](package-settings-gradle.nix) enables caching, the daemon
and parallel execution by default. For a build that must run serially,
use the following selection from a consumer with a utils submodule.

```nix
{
  packageSettings.gradle = import ./utils/nix/package-settings-gradle.nix {
    parallel = false;
  };
}
```

Check the active Gradle user home first. This preset owns the entire
`~/.gradle/gradle.properties` file. If it holds credentials, local paths,
unrelated preferences or project exceptions, leave it in place and decide
how those fields should be preserved before adoption. Never place account
details in the Nix store. To reverse an approved handoff, remove the preset,
verify the replacement profile and restore the prior user file after its
managed link is gone.

The [package tests](test-package-settings.nix) exercise missing and excluded
files, environment collisions, manual steps, selected LSP routes, conditional
compiler caching, policy validation and the serial Gradle override.
