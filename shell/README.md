# Shell defaults

The profile offers fish as the preferred interactive shell, with Bash and Zsh
available for compatibility. It does not change the account's login shell.
Starship uses the same configuration in all three; fish provides its native
completions, Zsh initializes its native completion system, and Bash loads
the packaged bash-completion. When `setup` is on PATH,
interactive shells load its completion script with `setup completions SHELL`.
No command fetches or applies configuration at startup.

The files are intended for a preview and conflict-aware installation. Review
existing startup files before adopting them; these are complete files, not a
merge of existing customizations. Ubuntu Classic supplies the Ubuntu and
Ubuntu Mono font families. `fzf`, `zoxide`, `eza`, `bat`, `ripgrep`, `fd`,
`jq`, `yq`, `direnv`, and `yazi` are available as standalone tools. Zoxide
also supplies `z` in interactive shells, and fzf supplies shell integration.
The prompt and aliases can be edited
or omitted by a consumer.
