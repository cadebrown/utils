# Shell defaults

The profile configures Zsh, Bash, Fish and Nushell side by side. Consumers
select their preferred interactive shell in the desktop and session settings. The OS owns the account login shell. Bash remains available for scripts and agents.
Zsh gets fuzzy Tab completion, history suggestions and syntax highlighting from the pinned packages. The profile generates native Rex completions for all four shells when Rex is selected. The Rex Nushell completer occupies the external completer slot, so review any existing custom completer before adoption.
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
direnv's approvals are local mutable state, not managed configuration.

These are complete files for conflict-aware installation, not merges. Preview
and back up existing startup files before adopting them, especially Bash's
`.bash_profile` (which loads `.bashrc` for interactive login shells), Fish's
`config.fish`, Zsh's `.zshrc`, the direnvrc and Atuin configuration. Nushell's
config is `Library/Application Support/nushell/config.nu` on macOS and
`.config/nushell/config.nu` on Linux. Its upstream initialization scripts and
`setup` completions are generated from the selected packages at build time,
not downloaded or regenerated at login. Bash, Fish and Zsh load `setup`
completions when the command is available. Nushell's managed config targets
Nushell 0.117 or newer.

Exclude any managed file through the consumer's conflict handling or Home
Manager's `workstation.excludedFiles`. Set `SETUP_SHELL_DISABLE=1` before
starting a shell to skip interactive hooks for that session. Nushell parses
declarations before it runs the guard, so aliases and commands may remain
available. Use `nu -n` for a completely clean Nushell session.
Restore backed-up startup files and remove the managed files to roll back;
keep or remove history and other mutable state separately. Ubuntu Classic
supplies Ubuntu and Ubuntu Mono fonts. `python3 shell/tests/smoke.py` exercises
installed shells in disposable homes. Run `cargo build --locked` first and put
Bash, Zsh, Fish, Nushell, Git, fzf, Atuin, direnv, zoxide and Starship on PATH.
`STARSHIP_TEST_BIN` can select a specific Starship binary. Run
`nix build --no-link ".#checks.$(nix eval --impure --raw --expr builtins.currentSystem).shells"`
to verify the generated scripts with the pinned package set.

References: [Atuin configuration](https://docs.atuin.sh/18.24/configuration/config/),
[direnv shell hooks](https://github.com/direnv/direnv/blob/master/docs/hook.md),
[Nushell direnv integration](https://www.nushell.sh/cookbook/direnv.html), and
[zoxide setup](https://github.com/ajeetdsouza/zoxide#installation).
