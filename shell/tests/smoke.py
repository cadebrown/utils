#!/usr/bin/env python3
"""Exercise managed startup files in disposable homes with locally installed tools."""
import argparse
import os
import re
from pathlib import Path
import shutil
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
parser = argparse.ArgumentParser()
parser.add_argument("--startup-only", action="store_true", help="Skip interactive PTY commands")
options = parser.parse_args()

def run(args, env, *, input=None):
    p = subprocess.run(args, env=env, input=input, text=True, capture_output=True)
    if p.returncode:
        raise AssertionError(f"{args}: {p.returncode}\n{p.stdout}\n{p.stderr}")
    return p

with tempfile.TemporaryDirectory(prefix="shell-smoke-") as directory:
    home = Path(directory)
    config = home / ".config"
    config.mkdir()
    (config / "fish").mkdir()
    (config / "atuin").mkdir()
    (config / "ripgrep").mkdir()
    shutil.copy(ROOT / "ripgrep-hidden", config / "ripgrep/hidden")
    shutil.copy(ROOT / "config.fish", config / "fish/config.fish")
    shutil.copy(ROOT / "atuin.toml", config / "atuin/config.toml")
    for name in ("bashrc", "zshrc"):
        (home / ("." + name)).write_text((ROOT / name).read_text() + (ROOT / "navigation.sh").read_text())
    shutil.copy(ROOT / "inputrc", home / ".inputrc")
    (home / ".bash_profile").write_text('case $- in *i*) [ ! -r "$HOME/.bashrc" ] || . "$HOME/.bashrc" ;; esac\n')
    # Start inside the sandbox so direnv sees no real project. In particular
    # never inherit BASH_ENV, custom history files, SSH sockets or user hooks.
    os.chdir(home)
    inherited = {key: os.environ[key] for key in ("PATH", "LANG", "LC_ALL", "USER", "LOGNAME")
                 if key in os.environ}
    inherited["TMPDIR"] = str(home)
    env = dict(inherited, HOME=str(home), XDG_CONFIG_HOME=str(config),
               XDG_DATA_HOME=str(home / "data"), XDG_CACHE_HOME=str(home / "cache"),
               XDG_STATE_HOME=str(home / "state"),
               ZDOTDIR=str(home), VIRTUAL_ENV=str(home / "venv"), TERM="dumb")
    if os.environ.get("STARSHIP_TEST_BIN"):
        env["PATH"] = str(Path(os.environ["STARSHIP_TEST_BIN"]).parent) + os.pathsep + env["PATH"]
    # Some system Bash startup files rebuild PATH from the account profile
    # before reading --rcfile. Make that profile the same disposable fixture.
    fakebin = home / ".nix-profile/bin"
    fakebin.mkdir(parents=True)
    for tool in ("bash", "zsh", "fish", "nu", "git", "starship", "fzf", "atuin",
                 "direnv", "zoxide", "rg"):
        target = shutil.which(tool, path=env["PATH"])
        if target:
            (fakebin / tool).symlink_to(target)
    env["PATH"] = str(fakebin) + os.pathsep + env["PATH"]
    for shell, args in [("bash", ["bash", "--noprofile", "--rcfile", str(home / ".bashrc"), "-c", "true"]),
                        ("zsh", ["zsh", "-c", "true"]), ("fish", ["fish", "-c", "true"])]:
        p = run(args, env)
        assert not p.stdout and not p.stderr, (shell, p.stdout, p.stderr)
    for shell, args in [("bash", ["bash", "--noprofile", "--rcfile", str(home / ".bashrc"), "-ic", "alias g; type y; printf '%s' \"$VIRTUAL_ENV\""]),
                        ("zsh", ["zsh", "-ic", "alias g; whence -w y; print -n $VIRTUAL_ENV"]),
                        ("fish", ["fish", "-ic", "abbr --show g; functions -q y; printf %s $VIRTUAL_ENV"])]:
        p = run(args, env)
        assert "git" in p.stdout and str(home / "venv") in p.stdout, (shell, p.stdout, p.stderr)
        if shell == "zsh":
            assert not p.stderr, p.stderr
    p = run(["bash", "--noprofile", "--norc", "-ic", 'source "$HOME/.bash_profile"; alias gst'], env)
    assert "git status" in p.stdout
    disabled = dict(env, SETUP_SHELL_DISABLE="1")
    p = subprocess.run(["bash", "--noprofile", "--rcfile", str(home / ".bashrc"), "-ic", "alias gst"], env=disabled, capture_output=True, text=True)
    assert p.returncode != 0 and "not found" in p.stderr
    print("Bash, Zsh and Fish: isolated startup, noninteractive silence, login, venv, opt-out passed")

    # Exercise the real generators. Missing tools must fail the check.
    init = home / "init"
    init.mkdir()
    for filename, args in [("fzf.nu", ["fzf", "--nushell"]),
                           ("zoxide.nu", ["zoxide", "init", "nushell"]),
                           ("atuin.nu", ["atuin", "init", "nu", "--disable-up-arrow"])]:
        (init / filename).write_text(run(args, env).stdout)
    (init / "starship.nu").write_text(run(["starship", "init", "nu"], env).stdout)
    setup = ROOT.parent / "target/debug/setup"
    (init / "setup.nu").write_text(run([str(setup), "completions", "nushell"], env).stdout)
    nu_config = home / "config.nu"
    nu_config.write_text('if not $nu.is-interactive or (($env.SETUP_SHELL_DISABLE? | default "") == "1") { return }\n' +
                         'let previous = $env.FZF_CTRL_R_COMMAND?\n$env.FZF_CTRL_R_COMMAND = ""\n' +
                         f'source "{init / "fzf.nu"}"\n' +
                         'if $previous == null { hide-env FZF_CTRL_R_COMMAND } else { $env.FZF_CTRL_R_COMMAND = $previous }\n' +
                         ''.join(f'source "{init / name}"\n' for name in ("zoxide.nu", "starship.nu", "atuin.nu", "setup.nu")) +
                         (ROOT / "config.nu").read_text())
    p = run(["nu", "--config", str(nu_config), "-c", "let unused = 1"], env)
    assert not p.stdout and not p.stderr, (p.stdout, p.stderr)
    p = run(["nu", "--config", str(nu_config), "-i", "-c", 'print ((which z | length) > 0); print ((which y | length) > 0); print $env.VIRTUAL_ENV'], env)
    assert p.stdout.splitlines()[-3:] == ["true", "true", str(home / "venv")], (p.stdout, p.stderr)
    print("Nushell: upstream Atuin/fzf/zoxide scripts, isolated startup, noninteractive silence passed")

    # Navigation happens in the caller. Spaces and shell metacharacters
    # belong to the directory name. Invalid levels leave the caller in place.
    navigation = home / "navigation"
    run(["git", "init", "-q", str(navigation)], env)
    for name, prefix, invalid in [
        ("bash", ["bash", "--noprofile", "--rcfile", str(home / ".bashrc"), "-ic"], "up 0 2>/dev/null"),
        ("zsh", ["zsh", "-ic"], "up 0 2>/dev/null"),
        ("fish", ["fish", "-ic"], "up 0 2>/dev/null"),
        ("nu", ["nu", "--config", str(nu_config), "-i", "-c"], "try { up 0 } catch {}"),
    ]:
        def show(cmd):
            return f"print ({cmd})" if name == "nu" else cmd
        commands = ["cd navigation", "mkcd 'space & punctuation/sub'", show("pwd"), invalid, show("pwd"),
                    "up 2", show("pwd"), "mkcd 'space & punctuation'", "groot",
                    show("pwd"), show("datestamp"), show("timestamp")]
        result = run([*prefix, "; ".join(commands)], env)
        lines = result.stdout.strip().splitlines()[-6:]
        nested = navigation / "space & punctuation/sub"
        assert [Path(p).resolve() for p in lines[:4]] == [nested.resolve()] * 2 + [navigation.resolve()] * 2, (name, lines)
        assert re.fullmatch(r"[0-9]{8}", lines[4]) and re.fullmatch(r"[0-9]{14}", lines[5]), lines
    print("Shared navigation, Git root, invalid levels and timestamp formats passed")

    p = run(["nu", "-n", "-i", "-c", 'print (which y | is-empty)'], disabled)
    assert p.stdout.strip() == "true", p.stdout
    if options.startup_only:
        raise SystemExit(0)
    # Exercise real line editors on a PTY. Kill every child even on failure.
    import pty
    import select
    import signal
    import time
    destination = home / "y-destination"
    destination.mkdir()
    (fakebin / "yazi").write_text('#!/bin/sh\nfor arg do case "$arg" in --cwd-file=*) printf %s "$TEST_YAZI_TARGET" > "${arg#--cwd-file=}";; esac; done\n')
    (fakebin / "yazi").chmod(0o755)
    env["TEST_YAZI_TARGET"] = str(destination)
    env["TERM"] = "dumb"
    env["PATH"] = str(ROOT.parent / "target/debug") + os.pathsep + env["PATH"]
    for name, command in [("bash", ["bash", "--noprofile", "--rcfile", str(home / ".bashrc"), "-i"]),
                          ("zsh", ["zsh", "-i"]), ("fish", ["fish", "-i"]),
                          ("nu", ["nu", "--config", str(nu_config), "-i"])]:
        project = home / f"project-{name}"
        project.mkdir()
        run(["git", "init", "-q", str(project)], env)
        (project / "status-fixture.txt").write_text("sample\n")
        (project / ".envrc").write_text("export SHELL_SMOKE_VALUE=approved\n")
        pid, fd = pty.fork()
        if pid == 0:
            os.execvpe(command[0], command, env)
        output = bytearray()
        def collect(seconds=0.7):
            deadline = time.monotonic() + seconds
            while time.monotonic() < deadline:
                ready, _, _ = select.select([fd], [], [], 0.05)
                if ready:
                    try:
                        output.extend(os.read(fd, 65536))
                    except OSError:
                        break
        def send(value):
            os.write(fd, value)
            collect()
        try:
            collect()
            send(b"g --version\n")
            assert b"git version" in output, (name, bytes(output[-1500:]))
            send(b"y\n")
            before = len(output)
            send(b"pwd\n")
            assert str(destination).encode() in output[before:], (name, bytes(output[-1500:]))
            send(f"z {project}\n".encode())
            before = len(output)
            send(b"pwd\n")
            assert str(project).encode() in output[before:], (name, bytes(output[-1500:]))
            before = len(output)
            send(b"gst --short\n")
            assert b"?? status-fixture.txt" in output[before:], (name, bytes(output[-1500:]))
            # This project starts unapproved; approving it is confined to this home.
            send(b"printenv SHELL_SMOKE_VALUE\n")
            assert b"approved\r\n" not in output, (name, bytes(output[-1500:]))
            send(b"direnv allow .\n")
            before = len(output)
            send(b"printenv SHELL_SMOKE_VALUE\n")
            assert b"approved" in output[before:], (name, bytes(output[-2000:]))
            send(b"cd ..\n")
            before = len(output)
            send(b"printenv SHELL_SMOKE_VALUE\n")
            assert b"approved\r\n" not in output[before:], (name, bytes(output[-1500:]))
            before = len(output)
            send(b"\x12")
            assert b"\x1b[?1049h" in output[before:], (name, bytes(output[-1500:]))
            send(b"\x03")
            before = len(output)
            send(b"printf PTY_%s RECOVERED\n")
            assert b"PTY_RECOVERED" in output[before:], (name, bytes(output[-1500:]))
        finally:
            try:
                os.kill(pid, signal.SIGKILL)
            except ProcessLookupError:
                pass
            os.waitpid(pid, 0)
            os.close(fd)
    print("PTY: Git shortcuts with status arguments, y, z, direnv approval and rollback, Ctrl-R recovery passed in all four shells")
