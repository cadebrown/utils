"""Check that every parallel unlock request gets an answer. Needs Python with jeepney and D-Bus.

Usage: test-gnome-keyring.py GNOME_KEYRING_PACKAGE
The bus, home and keyring are temporary. The prompt always fails to open, as in a session without a display.
"""

import os
import subprocess
import sys
import tempfile
import threading
import time
from pathlib import Path

ROOT, NAME = "/org/freedesktop/secrets", "org.freedesktop.secrets"
LOGIN = f"{ROOT}/collection/login"
BUS = """<!DOCTYPE busconfig PUBLIC "-//freedesktop//DTD D-Bus Bus Configuration 1.0//EN"
 "http://www.freedesktop.org/standards/dbus/1.0/busconfig.dtd">
<busconfig><type>session</type><listen>unix:tmpdir={0}</listen><servicedir>{0}/services</servicedir>
<policy context="default"><allow send_destination="*" eavesdrop="true"/><allow eavesdrop="true"/><allow own="*"/></policy>
</busconfig>
"""


def start(package):
    with tempfile.TemporaryDirectory(prefix="keyring-") as directory:
        root = Path(directory)
        for name in ("services", "home", "run"):
            (root / name).mkdir(mode=0o700)
        (root / "bus.conf").write_text(BUS.format(root))
        prompter = root / "prompter"
        prompter.write_text("#!/bin/sh\nsleep 0.2\nexit 1\n")
        prompter.chmod(0o700)
        (root / "services/prompter.service").write_text(
            f"[D-BUS Service]\nName=org.gnome.keyring.SystemPrompter\nExec={prompter}\n"
        )
        env = {"PATH": os.environ["PATH"], "HOME": str(root / "home"), "XDG_RUNTIME_DIR": str(root / "run")}
        command = ["dbus-run-session", f"--config-file={root}/bus.conf", "--", sys.executable, __file__, "--inside", package]
        return subprocess.run(command, env=env, timeout=60, check=False).returncode


def inside(package):
    from jeepney import DBusAddress, MatchRule, message_bus, new_method_call
    from jeepney.io.blocking import Proxy, open_dbus_connection

    def call(bus, path, interface, method, signature, *body):
        address = DBusAddress(path, NAME, f"org.freedesktop.Secret.{interface}")
        return bus.send_and_get_reply(new_method_call(address, method, signature, body), timeout=10).body

    def unlock(answers, leave_after=None):
        bus = open_dbus_connection(bus="SESSION")
        try:
            prompt = call(bus, ROOT, "Service", "Unlock", "ao", [LOGIN])[1]
            if prompt == "/":
                answers.append(True)
                return
            done = MatchRule(type="signal", interface="org.freedesktop.Secret.Prompt", member="Completed", path=prompt)
            Proxy(message_bus, bus).AddMatch(done)
            with bus.filter(done) as queue:
                call(bus, prompt, "Prompt", "Prompt", "s", "")
                if leave_after is not None:
                    time.sleep(leave_after)
                    return
                bus.recv_until_filtered(queue, timeout=8)
                answers.append(True)
        except TimeoutError:
            answers.append(False)
        finally:
            bus.close()

    def together(count, leaving=0):
        answers = []
        threads = [threading.Thread(target=unlock, args=(answers, 0.1)) for _ in range(leaving)]
        threads += [threading.Thread(target=unlock, args=(answers,)) for _ in range(count)]
        for thread in threads:
            thread.start()
        for thread in threads:
            thread.join()
        assert answers == [True] * count, f"{answers.count(True)} of {count} requests were answered"

    daemon = [f"{package}/bin/gnome-keyring-daemon", "--unlock", "--foreground", "--components=secrets"]
    process = subprocess.Popen(daemon, stdin=subprocess.PIPE, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    try:
        process.stdin.write(b"synthetic")
        process.stdin.close()
        bus = open_dbus_connection(bus="SESSION")
        for _ in range(100):
            if LOGIN in str(call(bus, ROOT, "Service", "Lock", "ao", [LOGIN])):
                break
            time.sleep(0.1)
        else:
            raise AssertionError("The keyring did not start")
        bus.close()
        together(1)
        together(6)
        together(1)
        together(2, leaving=4)
        together(1)
        assert process.poll() is None, "The daemon stopped"
    finally:
        process.kill()
        process.wait()
    print("Every parallel unlock request was answered, including after clients left.")


if __name__ == "__main__":
    if sys.argv[1] == "--inside":
        inside(sys.argv[2])
    else:
        raise SystemExit(start(sys.argv[1]))
