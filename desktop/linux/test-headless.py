"""Opt-in test. Only the synthetic desktop and its disposable clients are queried."""
import argparse
import json
import os
from pathlib import Path
import secrets
import signal
import shutil
import socket
import struct
import subprocess as sp
import time


def check(value, reason):
    if not value:
        raise RuntimeError(reason)


def frame(reader, writer):
    def receive(length):
        data = reader.read(length)
        check(len(data) == length, "incomplete RFB response")
        return data

    def send(data):
        writer.write(data)
        writer.flush()

    # This fixture does not open a listener or accept a caller-supplied socket.
    hello = receive(12)
    check(hello == b"RFB 003.008\n", "unexpected RFB version")
    send(hello)
    check(receive(2) == bytes([1, 1]), "expected local-only security negotiation")
    send(bytes([1]))
    check(receive(4) == bytes(4), "RFB security result")
    send(bytes([1]))
    info = receive(24)
    width, height = struct.unpack(">HH", info[:4])
    check((width, height) == (1280, 720), "unexpected display size")
    name_length = int.from_bytes(info[20:], "big")
    check(0 < name_length < 256 and info[4] in (8, 16, 32), "invalid server metadata")
    receive(name_length)
    send(struct.pack(">BBHi", 2, 0, 1, 0))
    send(struct.pack(">BBHHHH", 3, 0, 0, 0, 8, 8))
    check(receive(4) == bytes([0, 0, 0, 1]), "expected a framebuffer update")
    check(struct.unpack(">HHHHi", receive(12)) == (0, 0, 8, 8, 0), "expected a raw test tile")
    receive(64 * (info[4] // 8))  # Synthetic pixels discarded in memory.


def browser_check(cli, name, chromium):
    if not chromium.is_absolute() or not chromium.is_file():
        raise RuntimeError("pass an absolute Chromium executable path")
    playwright = shutil.which("playwright")
    check(playwright, "requires the Nix playwright-test package")
    module = Path(playwright).resolve().parents[1] / "lib/node_modules/playwright"
    check((module / "index.js").is_file(), "cannot find the Nix Playwright module")
    script = Path(__file__).resolve().with_name("test-browser.ts")
    sp.run(cli + ["run", name, "--", "unshare", "--user", "--map-current-user",
                  "--net", "--", "timeout", "23", "node", str(script), str(module), str(chromium)],
           check=True, timeout=28, stdin=sp.DEVNULL)


def smoke(program, chromium):
    name = "check-" + secrets.token_hex(5)
    cli = [program]
    runtime = Path("/run/user") / str(os.getuid()) / "agent-desktop" / name
    unit = f"workstation-agent-desktop-{name}.service"
    check(not runtime.exists(), "test path already exists")

    def invoke(op, *args):
        return sp.check_output(cli + [op, name, *args], timeout=25, stdin=sp.DEVNULL)

    def ipc(*args):
        return invoke("run", "--", "niri", "msg", "--json", *args)

    def wait_for(fn):
        for _ in range(60):
            if fn():
                return
            time.sleep(.1)
        raise RuntimeError("virtual output did not reach expected state")

    check(not json.loads(invoke("status"))["running"], "existing desktop")
    try:
        check(json.loads(invoke("start", "--demo"))["running"], "start failed")
        path = Path(invoke("socket").decode().strip())
        check(path == runtime / "vnc.sock" and path.is_socket(), "unexpected viewer socket")
        check(runtime.stat().st_mode & 0o777 == 0o700, "runtime directory permissions")
        check(path.stat().st_mode & 0o077 == 0, "socket permissions")
        check(sp.run(cli + ["start", name], stderr=sp.DEVNULL, timeout=4).returncode, "duplicate start")
        check(list(json.loads(ipc("outputs"))) == ["winit"], "not the virtual output")
        wait_for(lambda: any(w["app_id"] == "org.freedesktop.weston.flower"
                             for w in json.loads(ipc("windows"))))
        with socket.socket(socket.AF_UNIX) as client:
            client.settimeout(5)
            client.connect(str(path))
            with client.makefile("rb") as reader, client.makefile("wb") as writer:
                frame(reader, writer)
        ipc("action", "focus-workspace", "2")
        wait_for(lambda: any(w["name"] == "2" and w["is_focused"]
                             for w in json.loads(ipc("workspaces"))))
        # A fresh stdio viewer receives a new frame from the same compositor.
        with sp.Popen(cli + ["connect", name], stdin=sp.PIPE, stdout=sp.PIPE) as relay:
            try:
                frame(relay.stdout, relay.stdin)
            finally:
                relay.stdin.close()
                if relay.poll() is None:
                    relay.terminate()
        check(json.loads(invoke("status"))["running"], "disconnect stopped the desktop")
        print("PASS: private niri, virtual window, workspace switch, two RFB connections")
        if chromium:
            browser_check(cli, name, chromium)
    finally:
        if runtime.is_dir():
            invoke("stop")
        check(not runtime.exists(), "runtime directory still present")
        check(sp.run(["systemctl", "--user", "is-active", "--quiet", unit], timeout=4).returncode,
              "temporary unit is still active")
        print("PASS: temporary desktop stopped and runtime removed")


if __name__ == "__main__":
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--start-test-session", action="store_true", required=True)
    p.add_argument("--program", default="agent-desktop")
    p.add_argument("--chromium", type=Path, help="also test a disposable offline Wayland browser")
    args = p.parse_args()
    signal.signal(signal.SIGALRM, lambda *_: (_ for _ in ()).throw(TimeoutError("test timed out")))
    signal.alarm(85)
    smoke(args.program, args.chromium)
