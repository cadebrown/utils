# Shells and remote sessions

Choose where the process should live. A plain `ssh lab` opens a shell on the machine named `lab`. A network drop can end that shell. If you expect to come back later, open a Rex terminal or start a named tmux or Zellij session on that machine.

| Goal | What to use | After a disconnect |
| --- | --- | --- |
| Run one command, transfer a file or use an editor | Ordinary SSH | Retry only after checking what finished |
| Use the Mac app to manage remote tabs | Rex → Add Remote Host → `ssh://lab` | Reopen the terminal on the same server |
| Continue from another terminal | `ssh-resume lab build` | Repeat the command or use `ssh-resume --attach lab build` to require the existing tmux session |
| Explore Zellij's controls | `ssh-resume --zellij lab build` | Repeat the command. A recovered layout can show stopped programs |
| Change networks frequently | Add `--mosh` to either multiplexer command | Requires Mosh on both ends and a UDP route |

Each session belongs to the program that started it. Rex can reconnect to its own terminals. tmux and Zellij keep independent sessions. There is no automatic nesting, picker or connection on login. Use checkpoints or a service for work that must survive a reboot. [Rex remote access](https://www.superlogical.com/rex/docs/linux/remote-access), [tmux](https://man.openbsd.org/tmux.1), [Zellij](https://zellij.dev/documentation/session-resurrection.html) and [Mosh](https://mosh.org/) describe the different recovery models.

## At the prompt

| Task | Zsh, Bash, Fish and Nushell |
| --- | --- |
| Create and enter a folder | `mkcd 'demo project/src'` |
| Move to the parent or repository root | `up`, `up 2`, `groot` |
| Print the local date or a timestamp | `datestamp`, `timestamp` |
| Inspect branch tracking and divergence | `gb`, `gahead`, `gbehind` using the last fetch |
| Find an earlier command | Ctrl-R, then Enter to edit it |
| Complete a nested command | Type `wrangler d1 migrations ap` and press Tab |
| Complete a flag | Type `gwscli drive search_files --show-s` and press Tab |

The profile builds static suggestions for selected tools from pinned
Carapace metadata and reviewed fallback routes. The fallback does not run
the command on Tab. Native scripts keep their own behavior. Omit the extra
tables with `options.shell.offlineCompletions = false;`. Leave confidential
data off command lines even when local history filtering is enabled.

## Try a profile

In a [workstation profile](profile.md), the following example selects all four shells, a Zsh terminal, Ghostty on macOS, Foot on Linux and both multiplexers. It only renders a preview of the SSH settings.

```nix
{
  enable = [ "shell" "desktop" "remote" ];
  options = {
    desktop.interactiveShell = "zsh";
    remote = {
      interactiveShell = "zsh";
      zellij = true;
      ghosttyTerminfo = true;
      ssh.hosts = [ "lab" "build" ];
    };
  };
}
```

Open a new terminal to use the selected shell. Type `bash`, `fish`, `nu` or `zsh` to try another. Starship displays the prompt. Press Ctrl-R to search local Atuin history and Enter to edit a result before running it. Ctrl-T searches for a file. Alt-C changes directory. Use `z` to jump to a frequent directory or `y` to follow Yazi's last selection. Check `.envrc` before granting `direnv allow`. Keep secrets off command lines since native shell histories can keep separate copies.

Inspect `~/.config/setup/templates/ssh_config` before changing any active settings. The selected names go straight to DNS. For example, [MagicDNS](https://tailscale.com/docs/features/magicdns) lets an enrolled device use a peer's short name. The profile sets a 10-second connection timeout and four missed 30-second probes for those names. The roughly two-minute window detects a failed connection. It cannot keep a remote job alive. Host keys must already be verified.

## Take ownership of existing files

Back up conflicting files before adoption. Use `options.remote.ssh.mode = "managed";` when this profile should supply the whole client config. It includes exactly one managed host file. Use `"fragment"` to keep a separate entry point. On a managed Mac, `options.remote.ssh.macKeychain = true;` also selects Apple’s SSH in `ssh-resume`. Keys and trusted fingerprints are local state.

Set `options.remote.manageTmux = true;` for the XDG path, adding `options.remote.tmuxEntry = "home";` for `~/.tmux.conf` instead. A running server can mask a config mistake. Start an isolated server with a fresh `tmux -L` name to test the new entry. The optional `paneKeys` layout binds Ctrl-Space as prefix, Alt-H/J/K/L to focus and Alt-Enter to split. Alt-Q closes a pane immediately. Enabling `options.remote.allowApplicationClipboard` allows programs inside panes to write through OSC 52 when the terminal permits it. Treat incoming terminal output as a possible clipboard writer.

Both tmux profiles support mouse input, extended keys, and opening a new
window or split with the current working directory using prefix then `c`
or `v`. Use `options.remote.scrollbackLines` to change the 50,000-line
default in tmux and Zellij. Larger buffers raise potential memory use.
Ghostty uses a steady bar cursor, a hidden pointer during typing and a
silent bell in the workstation preset.

## Choose Rex on macOS

Add `options.remote.rex.enable = true;` and `options.desktop.rexFirst = true;` to select the proprietary app and the separate Ghostty backup shortcut. Review unfree package policy first. For a Linux user service import the same profile's `remoteHome` next to the Home Manager module. See the `remote/rex` recipe for versions, permissions and the final-logout behavior. Enter a name directly in Rex after SSH works. Check the operative account shell separately, especially for remote terminals.

```sh
just keys --rex terminal
just keys --rex --html > terminal-keys.html
```

![The Rex and Ghostty launch keys alongside Foot and tmux](review/rex-keys.png)

[View the phone layout](review/rex-phone.png) or [review the keymap](keys.md). The preset produces a writable-app settings template for OmniWM. Review and adopt it deliberately. Revert to the previous shortcut file or leave `rexFirst` off to restore the normal Ghostty selection.

## Group interactive work

Use the [Rex CLI](https://www.superlogical.com/rex/docs/automate/shell-scripting) for a visible shell. Check `rex --autostart=false whoami --json`, `rex client list --json` and `rex session ls --json` before starting another process. Select a specific connected client and session. Keep the quick terminal for F12.

Create a named session once with `rex new project --window work --json`. Keep its `session_id`. Use `rex window new -s "$session_id" logs --focus=false --json -- /absolute/path/to/log-reader` for a related process. Raise a requested window with `rex -C "$client_id" do session.select session_id="$session_id" window_id="$window_id"`. Inspect the exact active window and verify the visible result. Use a fresh terminal for user approval and keep the approved operation on that TTY. Leave existing shells and unrelated jobs alone.

The same tab should show the purpose, target, safe command, live output and final result. Keep interactive prompts attached to the terminal. For a non-interactive check, a private log can mirror safe output with `tee`. Use `pipefail` so a failing command stays visible as a failure. Never log a sign-in exchange. Close disposable probes only after checking that each exact process has ended.

## Check before applying

Run `just sessions-check` and `python3 remote/test.py` from the repository root. The tests inspect generated SSH configuration and exercise detached tmux sessions without contacting a real host. See `remote/tests/` for isolated Rex and Zellij continuity checks. Review shell startup file collisions and retain an independent working login until remote commands, clipboard behavior and reconnects have passed.
