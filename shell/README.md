# Shell defaults

The profile configures Zsh, Bash, Fish and Nushell side by side. Consumers
select their preferred interactive shell in the desktop and session settings. The OS owns the account login shell. Bash remains available for scripts and agents.
Zsh gets fuzzy Tab completion, history suggestions and syntax highlighting from the pinned packages.
The [Readline file](inputrc) enables bracketed paste in supporting clients,
prefix history on arrows and Ctrl-P/N, and Tab or Shift-Tab to cycle through
matches. The Nix Bash and macOS Bash have different Readline versions. Use
the pinned Bash for the full set. Preserve any existing `~/.inputrc` before
handing it over. An explicit `INPUTRC` can override the file per process.
The interactive files preserve the caller’s shell and PATH. In the Home Manager
module, opt into `workstation.manageLoginFiles = true;` to load the generated
session environment from `.profile`, `.zprofile` and `.bash_profile`. This
includes any explicitly selected Home Manager session paths. The option is off
by default. Back up local login files before handing them over. Inspect
`fish/conf.d` separately since Fish loads vendor and user snippets independently.

All four shells share Starship's `.config/starship.toml`, Git shortcuts (`g`,
`gst` for full status, `gd`, `gds` for diff statistics, `gdc` for staged
changes, `gl`, `gco`), `ll`/`la` for eza, `z` for zoxide, and `y` to leave yazi
in its last selected directory. fzf provides Ctrl-T and Alt-C; Atuin provides Ctrl-R while
leaving arrow keys for native history navigation. Atuin's Enter puts a result
on the command line for editing; a second Enter executes it. It records failed
commands and applies its built-in secrets filter. Automatic sync and update
checks are disabled. Native shell histories also remain active; Atuin's filter
does not sanitize those files. Avoid entering secrets on command lines.

Direnv is hooked interactively and only loads projects after an explicit
`direnv allow`. The managed direnvrc loads nix-direnv, which makes `use flake`
available in an approved `.envrc`; neither approval nor a project environment
is created automatically. Atuin history, shell history, zoxide's database and
direnv's approvals remain local mutable state.

## Navigation and history

`mkcd 'draft project/src'` creates a directory and enters it. Use `up` to
move up one level, `up 2` for two, or `groot` to return to the current
Git worktree root. The longest accepted climb is 99 levels. `datestamp`
prints a local date as `YYYYMMDD` and `timestamp` adds `HHMMSS`.

`gb` lists branch tracking and recent activity. `gahead` and `gbehind`
show commits on either side of the configured upstream, based on the last
fetch. Neither contacts a remote. Ctrl-R searches across local directories
in a compact Atuin panel with a preview. Starship shows background job
counts. Each shell keeps its own history file.

## Completion and search

The build generates Setup completions and, when selected, Rex completions
in isolation. Fish loads them on the first Tab. Zsh, Bash and Fish also use
the native completion directories in the user and system profiles. Nushell
loads the selected packages' native externs, including uv, Ruff and ty. Its
fallback delegates unmatched requests to the previous completer, including
Rex when selected.

Try Tab after `wrangler d1 migrations ap`, `gwscli drive search_files --show-s`
or `lake exe cache ge`. The fallback combines the locked
[Carapace spec export](https://github.com/carapace-sh/carapace-bin/blob/master/skills/carapace/references/update.md)
with [reviewed routes](completion/routes.json) for tools without complete
specs. The [generator](completion/generate.py) runs during a Nix build
with no client executables on its search path. It takes only static command
and flag names, ignoring executable actions. Nix selects the package names.
The provider table maps known exceptions such as Elan to `lake`.

On Tab, the [Rust reader](completion/choices.rs) reads NUL-separated words
from stdin, selects one immutable table, skips recognized option values and
stops at `--`. It never evaluates shell code, invokes the client, queries a
provider or saves command lines. Dynamic suggestions such as cloud resource
names require a separate provider. Native completion scripts retain their
own behavior. Check flags against the active project's tool version.
Set `options.shell.offlineCompletions = false;` to omit these extra tables.

Use `rgh PATTERN .` to include hidden files with smart case and previews of
long lines. Its [search preset](ripgrep-hidden)
still respects ignore files, skips VCS metadata, environment files, common
dependency directories and key files, and leaves symlinks unfollowed.
Ordinary `rg` and its configuration are unchanged. These exclusions cannot
identify all private material. Review matches before sharing.

The interactive shells keep an existing `MANPAGER` and otherwise use
`PAGER` or `less`. Bash adds history timestamps. Bash and Zsh let you
check a history expansion before executing it. Zsh skips repeats during
history search while keeping the original entries. In Fish, Alt-G inserts
a commit hash from a local fuzzy picker if the key was free. It never
executes the selected text.

## Adoption and checks

Home Manager installs complete startup files. Preview
and back up existing startup files before adopting them, especially Bash's
`.bash_profile` (which loads `.bashrc` for interactive login shells), Fish's
`config.fish`, Zsh's `.zshrc`, the direnvrc and Atuin configuration. Nushell's
config is `Library/Application Support/nushell/config.nu` on macOS and
`.config/nushell/config.nu` on Linux. Its upstream initialization scripts and
`setup` completions are generated from the selected packages at build time.
Nushell's managed config targets
Nushell 0.117 or newer.

Exclude any managed file through the consumer's conflict handling or Home
Manager's `workstation.excludedFiles`. Set `SETUP_SHELL_DISABLE=1` before
starting a shell to skip interactive hooks for that session. Nushell parses
declarations before it runs the guard, so aliases and commands may remain
available. Use `nu -n` for a completely clean Nushell session.
Restore backed-up startup files and remove the managed files to roll back.
Manage history and other mutable state separately. Ubuntu Classic
supplies Ubuntu and Ubuntu Mono fonts. `python3 shell/tests/smoke.py` exercises
installed shells in disposable homes. Add `--startup-only` to skip the
interactive command tests. Run `cargo build --locked` first and put
Bash, Zsh, Fish, Nushell, Git, fzf, Atuin, direnv, zoxide and Starship on PATH.
`STARSHIP_TEST_BIN` can select a specific Starship binary. Run
`nix build --no-link ".#checks.$(nix eval --impure --raw --expr builtins.currentSystem).shells"`
to verify the generated scripts with the pinned package set. This check
uses fake client commands, verifies noninteractive silence, and compares
all four shells against the same hidden-file fixture. To test Tab yourself,
inspect the line and use Ctrl-C to clear it without running the command.

See [Atuin configuration](https://docs.atuin.sh/18.24/configuration/config/),
[direnv shell hooks](https://github.com/direnv/direnv/blob/master/docs/hook.md),
[Nushell direnv integration](https://www.nushell.sh/cookbook/direnv.html), and
[zoxide setup](https://github.com/ajeetdsouza/zoxide#installation).
