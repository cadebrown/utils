# Resume a terminal on the same host

Use `ssh-resume` for interactive work that should keep running if the network drops. Use ordinary SSH for commands, file transfers, tunnels and editor integrations. Nothing runs at login.

```sh
remote/ssh-resume lab build
# Detach using your tmux prefix followed by d, then run the same command again.
remote/ssh-resume lab build
```

Use `remote/ssh-resume --attach lab build` when a missing session must fail instead of creating one. The session name is required and matched exactly. The default tmux prefix is Ctrl-b, but your configuration may choose a different prefix or detach binding.

The client needs OpenSSH. The destination needs `tmux` on the noninteractive shell's PATH. Verify the host key through a trusted channel before connecting for the first time. The helper requires a known host key and uses the existing SSH account, identities and routing. Use a direct machine name without a forced command. The helper accepts a hostname or `user@host`.

[tmux new-session -A](https://man.openbsd.org/tmux.1#new-session) attaches to the named session or starts one when absent. The default name is `main`. A new prompt can mean a different host, account, socket or a lost session. Check `ssh lab tmux ls` before restarting an expensive job. A reboot or a server policy that kills processes on logout can still end the job.

## What changes on the wire

The helper requests a terminal, bypasses connection sharing for this invocation and disables agent, X11 and port forwarding. Its connection timeout is 10 seconds. Four unanswered encrypted probes at 30-second intervals detect a dead connection in roughly two minutes. Reconnect explicitly by repeating the command. There is no retry loop for authentication failures. See the [OpenSSH flags](https://man.openbsd.org/ssh.1) and [client settings](https://man.openbsd.org/ssh_config.5).

For frequent network changes try `remote/ssh-resume --mosh lab build`. [Mosh](https://mosh.org/#usage) starts via SSH and then needs a working UDP path to the host, a UTF-8 locale and Mosh installed on both ends. A TCP jump host alone is insufficient. If UDP is unavailable, use the SSH form. This command never opens firewall ports or starts a companion tunnel.

## Zellij alternative

`remote/ssh-resume --zellij lab build` explicitly selects [Zellij](https://zellij.dev/documentation/commands.html) instead of tmux; add `--mosh` for Mosh transport. Zellij must be installed on the destination. This invokes its native `attach --create`: it can resurrect an exited saved session, restoring its layout and presenting commands to run under Zellij's own policy. It does not pass the flag that runs them immediately. A restored layout is not proof that the original processes survived. `--attach` is tmux-only and cannot be combined with `--zellij` because Zellij attach can resurrect an exited session.

An optional profile function, `import ./remote/mux/zellij.nix { inherit pkgs; }`, returns `packages` and `files` for a Zellij config with Zsh as the default shell, 50,000 lines of scrollback, copy-on-select disabled, locked initial mode and session serialization disabled. It does not add shell startup hooks or set keybindings. Apply only through your chosen configuration workflow; the file replaces the destination Zellij configuration, so reconcile any existing settings first. Disabling serialization for new sessions does not remove older saved sessions. In the standard Zellij keymap, Ctrl-g unlocks and locks controls; the keymap may be customized. See [session resurrection](https://zellij.dev/documentation/session-resurrection.html) and [keybindings](https://zellij.dev/documentation/keybindings.html).

## Interactive panes

The default tmux profile keeps Ctrl-B. Use prefix then `c` to open a
window in the current directory or `v` to split horizontally there. Prefix
then `s` opens the session tree unless `paneKeys` is enabled. That variant
retains the vertical split on `s`. Both profiles enable mouse support,
focus events and extended keys. Test RGB and modified keys with the
terminal actually used for remote access.

The default is 50,000 lines per pane in tmux and Zellij. For long logs set
`options.remote.scrollbackLines = 200000;` and start a fresh session.
Larger buffers consume more memory as they fill. This does not save session
output to disk or restore jobs after reboot.

## Optional settings

The profile exports the helper, tmux, Mosh and inactive SSH and tmux fragments. Select [Rex](rex/README.md) separately for its own native sessions. The packaged helper uses the supplied OpenSSH unless Apple Keychain support is selected. The standalone script uses the SSH on your PATH.

Set `options.remote.ssh.hosts = [ "lab" "build" ];` to tune the two names without overriding DNS, the account or the normal key selection. Mode `"preview"` only renders `~/.config/setup/templates/ssh_config`. Mode `"fragment"` additionally places `50-workstation.conf` in `~/.ssh/config.d/`. The existing config must include that directory before broad defaults. Mode `"managed"` owns `~/.ssh/config` and includes only that named file. Review previous wildcard includes and migrate any needed rules first. Choose `"fragment"` when a separate file should continue to own overrides. Home Manager stops on existing, unowned files. Reconcile those first. Use `share = false;` to turn off the 10-minute connection reuse window. Session recovery always uses a fresh connection.

Set `options.remote.ssh.controlPersistSecondsByHost.lab = 28800;` to keep ordinary SSH connections to `lab` reusable for eight idle hours. Other selected hosts keep the 600-second default. The override accepts only declared peers and positive integer seconds with sharing enabled. Zero would mean indefinite reuse in [OpenSSH](https://man.openbsd.org/ssh_config.5#ControlPersist). Remove the override to restore the default. Check the next connection's policy with `ssh -G lab` and inspect an existing master with `ssh -O check lab`. A longer window also lets other processes running as the same local user reuse that authenticated connection.

For macOS with `mode = "managed";`, set `macKeychain = true;` to retain [Keychain and agent loading](https://developer.apple.com/library/archive/technotes/tn2449/_index.html). That option also selects Apple’s SSH for the packaged helper, including the SSH leg of Mosh. Other builds of OpenSSH can parse the file and skip `UseKeychain`. A selected 1Password host opts out of automatic key addition.

Keep the personal SSH directory owner-only. Verify the host key separately. After enrollment, `onePasswordHosts = [ "lab" ];` assigns the [1Password agent](https://developer.1password.com/docs/ssh/agent/advanced/) only to the existing `lab` name. It replaces that host's agent socket, preserves disk identities and leaves other hosts and `SSH_AUTH_SOCK` alone. Test a fresh connection with `ssh -S none lab` before closing an existing login. Remove the name from that list to return to the previous agent.

To give ordinary SSH the same timeouts for one destination, place [ssh.conf](ssh.conf) at `~/.config/ssh-resume/ssh.conf` and include it inside the chosen block before broad defaults. OpenSSH generally takes the first value it encounters. Put any exception first.

```sshconfig
Host lab
    Include ~/.config/ssh-resume/ssh.conf
```

Inspect `ssh -G lab` and an unrelated host before connecting. The fragment leaves host verification, commands and PTY allocation to the caller. Remove the include to revert it.

Set `options.remote.manageTmux = true;` for a fresh home to source the fragment from `~/.config/tmux/tmux.conf`. Check for an existing `~/.tmux.conf`, which can take precedence. Use `tmuxEntry = "home";` to own `~/.tmux.conf` instead. Leave management off when preserving a separate entry point.

Select `paneKeys = true;` to use Ctrl-Space as the prefix, vi copy mode, Alt-H/J/K/L for focus, Alt-Enter to split along the longer edge and Alt-1 through Alt-9 to jump between windows. Alt-Q closes the pane immediately. Check what the local desktop intercepts before using the directional map. The default [external clipboard mode](https://github.com/tmux/tmux/wiki/Clipboard) limits writes to explicit tmux copies. Set `allowApplicationClipboard = true;` to allow programs inside panes to set tmux buffers and the outside clipboard through OSC 52. This includes remote program output. The outer terminal must also permit clipboard writes.

On the **destination**, [tmux.conf](tmux.conf) keeps detached sessions alive, sets a 50,000-line history for new panes and enables focus events. To try it independently, start a disposable server with `tmux -L trial -f "$HOME/.config/ssh-resume/tmux.conf" new` using an unused socket name. Exit the trial shell when done. For future servers add `source-file ~/.config/ssh-resume/tmux.conf` to your tmux configuration. Remove that line to revert for the next server. Leave existing sessions running until their work finishes.

## Offline check

From the checkout run `python3 remote/test.py` with Python 3.8+, OpenSSH, Zsh and tmux installed. It checks SSH scope with `ssh -G`, captures both transports with stand-ins, and detaches and reattaches a real tmux client on an isolated socket, including exact-match failure. Try the [optional local continuity checks](tests/README.md) for real Zellij and Rex processes. It makes no connection to a remote host.
