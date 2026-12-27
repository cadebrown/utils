# Resume a terminal on the same host

Use `ssh-resume` for interactive work that should keep running if the network drops. Use ordinary SSH for commands, file transfers, tunnels and editor integrations. Nothing runs at login.

```sh
remote/ssh-resume lab build
# Detach with Ctrl-b, then d. Run the same command again.
remote/ssh-resume lab build
```

The client needs OpenSSH. The destination needs `tmux` on the noninteractive shell's PATH. Verify the host key through a trusted channel before connecting for the first time. The helper requires a known host key and uses the existing SSH account, identities and routing. Choose a stable host alias without a forced remote command. Use an alias for IPv6 or unusual names.

[tmux new-session -A](https://man.openbsd.org/tmux.1#new-session) attaches to the named session or starts one when absent. The default name is `main`. A new prompt can mean a different host, account, socket or a lost session. Check `ssh lab tmux ls` before restarting an expensive job. A reboot or a server policy that kills processes on logout can still end the job.

## What changes on the wire

The helper requests a terminal, bypasses connection sharing for this invocation and disables agent, X11 and port forwarding. Its connection timeout is 12 seconds. Three unanswered encrypted probes at 20-second intervals detect a dead connection in roughly a minute. Reconnect explicitly by repeating the command. There is no retry loop for authentication failures. See the [OpenSSH flags](https://man.openbsd.org/ssh.1) and [client settings](https://man.openbsd.org/ssh_config.5).

For frequent network changes try `remote/ssh-resume --mosh lab build`. [Mosh](https://mosh.org/#usage) starts via SSH and then needs a working UDP path to the host, a UTF-8 locale and Mosh installed on both ends. A TCP jump host alone is insufficient. If UDP is unavailable, use the SSH form. This command never opens firewall ports or starts a companion tunnel.

## Optional settings

The Nix function exports the helper, tmux, Mosh and two inactive fragments. The packaged helper uses the supplied OpenSSH. If a platform-specific SSH extension is required, the standalone script uses the SSH on your PATH. Neither route replaces a main configuration file.

To give ordinary SSH the same timeouts for one destination, place [ssh.conf](ssh.conf) at `~/.config/ssh-resume/ssh.conf` and include it inside the chosen block before broad defaults. OpenSSH generally takes the first value it encounters. Put any exception first.

```sshconfig
Host lab
    HostName lab.example.com
    Include ~/.config/ssh-resume/ssh.conf
```

Inspect `ssh -G lab` and an unrelated host before connecting. The fragment leaves host verification, commands and PTY allocation to the caller. Remove the include to revert it.

On the **destination**, [tmux.conf](tmux.conf) keeps detached sessions alive, sets a 50,000-line history for new panes and enables focus events. To try it independently, start a disposable server with `tmux -L trial -f "$HOME/.config/ssh-resume/tmux.conf" new` using an unused socket name. Exit the trial shell when done. For future servers add `source-file ~/.config/ssh-resume/tmux.conf` to your tmux configuration. Remove that line to revert for the next server. Leave existing sessions running until their work finishes.

## Offline check

From the checkout run `python3 remote/test.py` with Python 3.8+, OpenSSH and tmux installed. It checks SSH scope with `ssh -G`, captures both transports with stand-ins, and detaches and reattaches a real tmux client on an isolated socket. It makes no connection to a remote host.
