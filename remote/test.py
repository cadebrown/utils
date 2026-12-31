"""Offline checks. Requires Python 3, OpenSSH, Zsh and tmux on a Unix host."""

import os
import pty
import shlex
import shutil
import subprocess as sp
import tempfile
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parent
HELPER = ROOT / "ssh-resume"


def ssh_config(config, *args):
    master, slave = pty.openpty()
    try:
        output = sp.check_output(
            ["ssh", "-F", config, "-G", *args], text=True, stdin=slave
        )
    finally:
        os.close(slave)
        os.close(master)
    return dict(line.split(" ", 1) for line in output.splitlines() if " " in line)


def capture(env, *args, expected=37):
    # Intercept both transports before they can read a real SSH configuration.
    record = Path(env["RECORD"])
    record.unlink(missing_ok=True)
    master, slave = pty.openpty()
    try:
        proc = sp.run([HELPER, *args], env=env, stdin=slave, stdout=slave,
                      stderr=sp.PIPE, timeout=5, text=True)
        assert proc.returncode == expected, (args, proc.returncode, proc.stderr)
    finally:
        os.close(slave)
        os.close(master)
    if expected == 2:
        assert not record.exists()
        return
    transport, *argv = record.read_text().splitlines()
    assert transport == ("mosh" if args[0] == "--mosh" else "ssh")
    return argv


def test_client(tmp, env):
    for name in ["ssh", "mosh"]:
        stub = tmp / name
        stub.write_text('#!/bin/sh\nprintf "%s\\n" "${0##*/}" "$@" > "$RECORD"\nexit 37\n')
        stub.chmod(0o700)
    for args in [[], ["-V"], ["a", ""], ["a", "-x"], ["a", "a;b"], ["a", "b", "c"],
                 ["--mosh", "-oProxyCommand=bad"], ["a@-b"], ["a b"], ["--attach", "lab"], ["--zellij", "--attach", "lab", "build"]]:
        capture(env, *args, expected=2)
    assert sp.run([HELPER, "lab"], env=env, stdin=sp.DEVNULL,
                  capture_output=True).returncode == 2
    assert not Path(env["RECORD"]).exists()

    config = tmp / "ssh_config"
    config.write_text(f'Host lab\n  Include "{ROOT / "ssh.conf"}"\n')
    selected = ssh_config(config, "lab", "true")
    control = ssh_config("/dev/null", "other.invalid", "true")
    assert ssh_config(config, "other.invalid", "true") == control
    assert selected["serveraliveinterval"] == "30"
    assert selected["serveralivecountmax"] == "4"
    assert selected["connecttimeout"] == "10"
    assert selected["requesttty"] == "auto" and "remotecommand" not in selected
    assert selected["stricthostkeychecking"] == control["stricthostkeychecking"]
    assert selected["forwardagent"] == selected["forwardx11"] == "no"

    argv = capture(env, "guest@lab")
    assert argv[-8:] == ["-t", "--", "guest@lab", "tmux", "new-session", "-A", "-s", "main"]
    roaming = capture(env, "--mosh", "lab", "run-2")
    assert roaming[1:] == ["--", "lab", "tmux", "new-session", "-A", "-s", "run-2"]
    assert shlex.split(roaming[0].split("=", 1)[1]) == ["ssh", *argv[:-8]]
    exact = capture(env, "--attach", "guest@lab", "build")
    assert exact[-7:] == ["-t", "--", "guest@lab", "tmux", "attach-session", "-t", "'=build'"]
    # Reproduce OpenSSH's joined remote command, including Zsh's = expansion.
    for name in ("main", "ls"):
        captured = capture(env, "--attach", "lab", name)[-4:]
        parsed = sp.check_output(
            ["zsh", "-f", "-c", 'tmux() { print -rl -- "$@" }; ' + " ".join(captured)],
            env=env, text=True, timeout=5,
        ).splitlines()
        assert parsed == ["attach-session", "-t", "=" + name]
        if name == "main":
            reattach = parsed
    roaming_exact = capture(env, "--mosh", "--attach", "lab", "build")
    assert roaming_exact[1:] == ["--", "lab", "tmux", "attach-session", "-t", "=build"]
    zellij = capture(env, "--zellij", "lab", "build")
    assert zellij[-7:] == ["-t", "--", "lab", "zellij", "attach", "--create", "build"]
    roaming_zellij = capture(env, "--mosh", "--zellij", "lab", "build")
    assert roaming_zellij[1:] == ["--", "lab", "zellij", "attach", "--create", "build"]
    config.write_text("""Host lab
  ForwardAgent yes
  ForwardX11 yes
  ControlMaster auto
  ControlPath /tmp/unused-%C
  LocalForward 12345 localhost:54321
  RemoteForward 33333 localhost:44444
""")
    effective = ssh_config(config, *argv)
    assert effective["forwardagent"] == effective["forwardx11"] == "no"
    assert effective["stricthostkeychecking"] in ("yes", "true")
    assert effective["clearallforwardings"] == "yes"
    assert not {"localforward", "remoteforward", "controlpath"} & effective.keys()
    for key in ["serveraliveinterval", "serveralivecountmax", "connecttimeout"]:
        assert effective[key] == selected[key]
    return argv[-5:], reattach


def test_reattach(tmp, env, command, reattach):
    # Exercise the normal config lookup in a fresh home, with no -f override.
    fragment = tmp / ".config/ssh-resume/tmux.conf"
    fragment.parent.mkdir(parents=True)
    zsh = shutil.which("zsh", path=env["PATH"])
    assert zsh
    fragment.write_text((ROOT / "tmux.conf").read_text() + f'set -g default-shell "{zsh}"\n')
    config = tmp / ".config/tmux/tmux.conf"
    config.parent.mkdir()
    config.write_text("source-file ~/.config/ssh-resume/tmux.conf\nset -g default-command 'exec cat'\n")
    mux = [command[0], "-S", str(tmp / "sock")]

    def query(*args):
        return sp.check_output([*mux, *args], env=env, text=True, timeout=5).strip()

    try:
        panes = []
        for attempt in range(2):
            master, slave = pty.openpty()
            try:
                client_command = command[1:] if attempt == 0 else reattach
                client = sp.Popen([*mux, *client_command], env=env, stdin=slave,
                                  stdout=slave, stderr=sp.PIPE, text=True)
                deadline = time.monotonic() + 5
                while time.monotonic() < deadline:
                    if client.poll() is not None:
                        raise AssertionError(client.stderr.read())
                    if (tmp / "sock").exists() and query("list-clients", "-F", "#{session_name}") == "main":
                        break
                    time.sleep(0.05)
                else:
                    raise AssertionError("tmux client did not attach")
                panes.append(query("list-panes", "-F", "#{pane_pid}"))
                query("detach-client", "-s", "main")
                assert client.wait(timeout=5) == 0
                assert query("list-sessions", "-F", "#{session_attached}") == "0"
                if attempt == 0:
                    missing = sp.run([*mux, "attach-session", "-t", "=mai"], env=env,
                                     stdin=slave, stdout=slave, stderr=sp.PIPE, timeout=5)
                    assert missing.returncode != 0
                    assert query("list-sessions", "-F", "#{session_name}") == "main"
            finally:
                os.close(slave)
                os.close(master)
        assert panes[0].isdigit() and panes[0] == panes[1]
        assert query("show-options", "-gv", "default-shell") == zsh
        assert query("show-options", "-gv", "history-limit") == "50000"
        query("source-file", str(ROOT / "tmux.conf"))
        assert query("show-options", "-gv", "destroy-unattached") == "off"
        assert query("show-options", "-sv", "set-clipboard") == "external"
        assert query("show-options", "-gv", "prefix") == "C-b"
        assert query("show-options", "-gv", "mouse") == "on"
        assert query("show-options", "-sv", "extended-keys") == "on"
        assert query("show-options", "-gv", "default-terminal") == "tmux-256color"
        assert "pane_current_path" in query("list-keys", "-T", "prefix", "c")
        assert "choose-tree" in query("list-keys", "-T", "prefix", "s")
        query("source-file", str(ROOT / "mux/panes.conf"))
        assert query("show-options", "-gv", "prefix") in {"C-Space", "C-@"}
        assert query("show-options", "-gv", "mouse") == "on"
        assert query("show-options", "-gwv", "mode-keys") == "vi"
        assert "split-window" in query("list-keys", "-T", "root", "M-Enter")
        assert "select-pane" in query("list-keys", "-T", "root", "M-h")
        assert "select-window" in query("list-keys", "-T", "root", "M-9")
        assert "copy-selection-and-cancel" in query("list-keys", "-T", "copy-mode-vi", "y")
    finally:
        if (tmp / "sock").exists():
            query("kill-server")


if __name__ == "__main__":
    with tempfile.TemporaryDirectory(dir="/tmp", prefix="remote test ") as directory:
        tmp = Path(directory)
        env = dict(HOME=directory, SHELL="/bin/sh", TERM="xterm-256color",
                   RECORD=str(tmp / "args"), PATH=f"{tmp}:{os.environ['PATH']}")
        test_reattach(tmp, env, *test_client(tmp, env))
        print("PASS: SSH scope, transport arguments, error handling, tmux reattachment and pane keys")
