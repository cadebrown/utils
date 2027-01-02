# View a Linux agent desktop from macOS or Linux

With an existing Linux session named `demo` and a trusted SSH destination `example`, run one of these in a local graphical session on macOS or Linux.

```sh
agent-desktop-view example demo
agent-desktop-view example demo --control
```

The first command opens a view-only window. The second also allows keyboard and pointer input when the server permits it. Both leave clipboard sharing, remote resizing and automatic reconnect off. Linux also disables sending and receiving the X11 primary selection. The viewer requests a shared connection so observing a session does not evict another viewer. Closing the window ends this connection. It leaves the Linux session and its jobs running.

[Start a remote desktop separately](../linux/agent-desktop.md) with the Linux `agent-desktop` command. Connecting to an existing session does not start a remote application. The server can enforce read-only input. A viewer preference alone cannot restrict a user who already has command access to that account.

## Transport

```text
TigerVNC → private local socket → OpenSSH → private Linux socket → named virtual display
```

The viewer uses its normal SSH destination and identity settings. Verify the host key before first use. No agent or X11 forwarding is needed. A dedicated SSH connection obtains the path with `agent-desktop socket demo`. The launcher only accepts `/run/user/<uid>/agent-desktop/demo/vnc.sock` for this request. It adds one [OpenSSH Unix socket forward](https://man.openbsd.org/ssh.1#L) to that same connection in a fresh owner-only directory. No VNC TCP port, public URL, host display service or inbound desktop permission is needed.

The VNC protocol inside SSH has no separate password. Only use it with a server that restricts access to its private socket. The SSH connection authenticates the remote host and user. A second graphical session under the same Linux account still shares that account's files and privileges. For a separate trust boundary, use a dedicated account or virtual machine.

The [TigerVNC viewer](https://tigervnc.org/doc/vncviewer.html) supports Unix sockets and explicit clipboard controls. It runs in the foreground with a disposable home and private XDG configuration, cache, data and state directories. The local Wayland display and runtime directory or X11 display and authority remain available to the viewer. SSH uses the original login environment. The viewer starts from an empty environment with a fixed tool path and only the local user, locale, disposable directories and required display variables. It receives no SSH agent socket, provider tokens or D-Bus session address. This limits inherited variables only. The viewer still runs as the local user. macOS Screen Sharing is useful for ordinary VNC addresses, but a TCP bridge would be needed here. A browser viewer would also need a protocol bridge. The CLI avoids both and creates no login service. Run it only when you need the display.

## Verify and recover

- Use `agent-desktop-view --help` to check the local command without connecting. The Nix package is `import ./desktop/agent-desktop-view { inherit pkgs; }`. It uses the pinned source-built viewer and completes its ad hoc bundle signature on macOS.
- If lookup fails, check `ssh example agent-desktop status demo`. Confirm that the remote shell prints no startup text for commands and that the session name matches. If the connection cannot forward the socket, check the SSH server's stream-local forwarding policy. Keep the remote socket private.
- Reopen the viewer after a disconnect. A dedicated control master exits on cleanup and expires after 30 seconds without active channels. The launcher does not close existing interactive SSH sessions or change normal connection sharing.
- From the repository root, run `bash desktop/agent-desktop-view/test.sh`. The tests replace both SSH and the viewer with file-only fixtures. For a separate live acceptance test, use a disposable Linux session with synthetic data. Confirm read-only viewing, explicit control, unchanged local and remote clipboards, concurrent viewing and an intact session after closing.

## A local macOS guest

A Linux desktop cannot run native Mac applications. For a separate Mac GUI on Apple silicon, use an [Apple Virtualization macOS guest](https://developer.apple.com/documentation/virtualization/running-macos-in-a-virtual-machine-on-apple-silicon) with its own account and disk. [UTM](https://docs.getutm.app/guest-support/macos/) can obtain a compatible restore image and display the guest locally. [Tart](https://tart.run/quick-start/) is an alternative for repeatable CLI-driven image creation and clones.

Keep the host clipboard, home directories, credentials and USB devices out of the guest. Give the guest only the project data and network access the task requires. A VM needs its own enrollment, software licenses, permissions and patching. This viewer does not create a VM, grant access to a Mac session or install a virtualization manager.
