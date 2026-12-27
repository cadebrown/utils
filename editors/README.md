# Editor and desktop templates

The profile installs Helix and provides editable templates under
`~/.config/setup/templates`. Nothing here changes an active editor configuration
or desktop association. Preview and merge the Helix and VS Code settings into
the appropriate application config for the platform, preserving existing
settings. VS Code itself is not installed by this profile. The Linux MIME
association example chooses `code.desktop` for plain text and JSON; it requires
a corresponding installed desktop entry. Review and merge it into the desktop's
`mimeapps.list` only if desired. Desktop associations are platform-specific;
the template does not configure macOS Launch Services.

On macOS inspect the `vscode.duti` template. Record previous associations and check that VS Code is registered before explicitly using `duti ~/.config/setup/templates/vscode.duti`. Verify a sample of text, JSON, Markdown and source files in Finder. Keep images, movies, mail, PDF and browser links with their native viewers. On Linux, merge the matching keys into the existing mimeapps file, confirming the installed desktop ID first.
