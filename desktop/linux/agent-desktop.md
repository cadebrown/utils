# An on-demand niri desktop

Use a virtual desktop when an agent needs a visible Linux application on a monitorless workstation. SSH and background services operate independently. Installing the package starts nothing.

## Start, see and stop

Run these on Linux as the normal account with a running systemd user manager. The optional demo opens a disposable flower window.

```sh
agent-desktop start demo --demo
agent-desktop status demo
agent-desktop run demo -- niri msg --json outputs
```

From macOS or Linux with the [viewer](../agent-desktop-view/README.md), use a trusted SSH destination. In this example the host is `example`.

```sh
agent-desktop-view example demo
agent-desktop-view example demo --control
```

The first command opens a view-only connection. The second requests input control. To enforce observation only at the server, add `--view-only` when starting the Linux session. Closing the viewer leaves the desktop available. Reconnect with the same command. A user manager that ends at logout also ends its services. Check `loginctl show-user "$USER" -p Linger` before relying on persistence beyond the last SSH connection.

On Linux, pass a command with explicit arguments after `--`. It uses the virtual desktop and runs in the foreground. Keep the controlling terminal open, or use an existing persistent terminal such as Rex for work that should survive an SSH disconnect.

```sh
agent-desktop run demo -- niri msg action focus-workspace 2
agent-desktop run demo -- foot /bin/sh
```

The session has three named workspaces and a native 1280 × 720 Wayland output. Use Mod+1 through Mod+3 to change workspace, and Mod+Left or Mod+Right to move between columns. X11-only applications, desktop portals, login keyrings and the main desktop's shortcuts are outside this session.

Save artifacts explicitly to a project or another durable directory, close application jobs and then run:

```sh
agent-desktop stop demo
agent-desktop status demo
```

The final status should contain `"running":false`. The service manager removes its runtime directory, **including the temporary home**. Applications invoked through `run` are separate processes. Stop their own work before closing the display. No unit is enabled for the next login or reboot.

## Isolation and transport

The Linux command uses [Weston's headless backend](https://wayland.pages.freedesktop.org/weston/toc/running-weston.html), software rendering and a [nested niri compositor](https://github.com/niri-wm/niri/blob/v26.12/src/niri.rs). Its minimal KDL has no user startup commands. It omits `--session` and disables Xwayland. The compositor and viewer service run inside one transient unit with only Unix sockets enabled. Children receive a fresh environment, private XDG paths, an isolated home and no inherited display, desktop bus or SSH agent.

The server binds [wayvnc](https://github.com/any1/wayvnc/tree/v0.10.2) to a Unix socket within a directory accessible only to its owner. `agent-desktop socket demo` prints the path for SSH forwarding. `agent-desktop connect demo` carries binary RFB bytes on standard input and output for compatible clients. It rejects interactive terminals. Neither mode opens a TCP port. Keep VNC inside SSH. The socket has no separate VNC password, so never publish it or relay it to a network address. The companion viewer disables clipboard sharing in both directions.

The Linux account owns all session files. Programs run through `run` retain that user's privileges, filesystem access and normal network capabilities. A fresh home prevents accidental reuse of application preferences but cannot isolate untrusted code from other resources of the same user. Use a dedicated account or VM for a separate trust boundary. Never pass credentials on the command line.

## Desktop applications and browser agents

Run each client or automation process inside the selected display with `agent-desktop run demo -- PROGRAM`. The command starts in the virtual home. Use absolute project paths and supply any needed working directory inside the application. Verify that the expected window appears using `agent-desktop run demo -- niri msg --json windows`. Keep the output private. Avoid client or helper modes that intentionally find existing browser or desktop sessions.

For an isolated browser test, run Node inside this environment with a project-local [Playwright](https://playwright.dev/docs/api/class-browsertype#browser-type-launch) installation. Launch a new Chromium instance with `headless: false`, `chromiumSandbox: true` and `--ozone-platform=wayland`. Use the normal Playwright pipe and a fresh context. No CDP TCP listener, browser cloning or personal account is needed. A test using the default headless browser will not display a window.

Terminal agents can launch native Wayland clients through the same command and inspect the private niri IPC state. A VNC viewer with input enabled can operate the windows. This does not redirect a desktop application's existing Computer Use tools from another machine. Such a client needs explicit support for this remote display or its own approved in-session control adapter.

## Validate without a physical login

From the public project on Linux, build the package and explicitly opt into the smoke test.

```sh
result=$(nix build --no-link --print-out-paths --impure --expr '
  import ./desktop/linux/agent-desktop.nix {
    pkgs = (import ./nix/test-nixpkgs.nix).legacyPackages.${builtins.currentSystem};
  }')
python3 -IB desktop/linux/test-headless.py --program "$result/bin/agent-desktop" --start-test-session
```

The test creates one random session, confirms a synthetic Wayland window and workspace transition, checks owner-only permissions, receives a tiny test tile in memory over two connections and stops the service. It saves no images, requests no account access and leaves the login compositor alone. Check service startup errors with `journalctl --user -u workstation-agent-desktop-demo.service`. Use the actual session name. Keep raw logs local.

Optionally pass `--chromium /absolute/path/to/chromium` to include [the offline browser fixture](test-browser.ts). It uses the Nix `playwright-test` package on PATH, a TypeScript-capable Node, and a disposable unprivileged user and network namespace. This check fails if those namespaces are unavailable. Keep browser sandboxing enabled.

This validates a nested compositor, isolated IPC and the viewer transport. Physical GPU and monitor modes, VRR, input devices, real login and unlock, suspend, audio, portal approvals and the ordinary clipboard still require their own graphical checks.
