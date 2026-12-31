"""Exercise only disposable paths. Pass --qmd for a real loopback transport check."""

import argparse
import http.client
import json
import os
import shutil
import socket
import sqlite3
import subprocess
import tempfile
import time
from pathlib import Path


def render(name, **args):
    expression = f"""
      let lib = (import ../../nix/test-nixpkgs.nix).lib;
      in import ./{name}.nix ((builtins.fromJSON (builtins.getEnv "FIXTURE")) // {{ inherit lib; }})
    """
    return subprocess.check_output(
        ["nix", "eval", "--offline", "--impure", "--raw", "--expr", expression],
        env={**os.environ, "FIXTURE": json.dumps(args)},
        text=True,
        cwd=Path(__file__).parent,
        timeout=30,
    )


def run(home, text, *, loaded="", success=True):
    result = subprocess.run(
        [shutil.which("bash"), "-eu", "-c", text],
        check=False,
        env={
            "HOME": str(home),
            "LOADED": loaded,
            "QMD_HOST": "0.0.0.0",
            "QMD_ALLOWED_ORIGINS": "*",
            "QMD_EMBED_MODEL": "ignored",
        },
        cwd=home,
        capture_output=True,
        text=True,
        timeout=10,
    )
    assert (result.returncode == 0) == success, result.stderr
    return result.stdout


def launcher(home, exe, address="127.0.0.1", port=8181):
    return render(
        "command",
        executable=str(exe),
        index="sample",
        address=address,
        port=port,
        path="/usr/bin:/bin",
        env="/usr/bin/env",
        empty=str(home / "empty"),
    )


def check(home):
    (home / "empty").mkdir()
    previous = "example.old-qmd"
    plist = home / "Library/LaunchAgents" / (previous + ".plist")
    plist.parent.mkdir(parents=True)
    ctl = home / "launchctl"
    ctl.write_text('#!/bin/sh\n[ "$1" = print ] && [ "$2" = "$LOADED" ]\n')
    ctl.chmod(0o700)
    guard = render("guard", legacyLabel=previous, launchctl=str(ctl))
    run(home, guard)
    for domain in ("gui", "user"):
        run(home, guard, loaded=f"{domain}/{os.getuid()}/{previous}", success=False)
    plist.write_text("old")
    run(home, guard, success=False)
    assert plist.read_text() == "old"

    spy = home / "fake qmd"
    spy.write_text("""#!/bin/sh
set -eu
[ -z "${LOADED:-}${QMD_HOST:-}${QMD_ALLOWED_ORIGINS:-}${QMD_EMBED_MODEL:-}" ]
[ "$INDEX_PATH" = "$HOME/.cache/qmd/sample.sqlite" ]
[ "$QMD_CONFIG_DIR" = "$HOME/empty" ]
[ "$PWD" = "$HOME" ]
echo "$@"
""")
    spy.chmod(0o700)
    command = launcher(home, spy)
    db = home / ".cache/qmd/sample.sqlite"
    assert run(home, command) == "" and not db.exists()
    db.parent.mkdir(parents=True)
    db.touch()
    assert run(home, command) == "" and db.stat().st_size == 0
    with sqlite3.connect(db) as conn:
        conn.execute("CREATE TABLE fixture(id INTEGER)")
    assert run(home, command, loaded="ignored").strip() == (
        "--index sample mcp --http --host 127.0.0.1 --port 8181"
    )
    print(
        "Checked previous owners, missing and empty databases, isolated environment and exact arguments."
    )


def transport(home, exe, address, family):
    with socket.socket(family) as sock:
        sock.bind((address, 0))
        port = sock.getsockname()[1]
    command = launcher(home, exe, address, port)
    process = subprocess.Popen(
        [shutil.which("bash"), "-eu", "-c", command],
        cwd=home,
        env={"HOME": str(home)},
        stdout=subprocess.DEVNULL,
        stderr=subprocess.PIPE,
    )
    try:
        for _ in range(60):
            if process.poll() is not None:
                raise RuntimeError(process.stderr.read().decode())
            try:
                client = http.client.HTTPConnection(address, port, timeout=2)
                client.request("GET", "/health")
                assert json.load(client.getresponse())["status"] == "ok"
                client.close()
                break
            except ConnectionRefusedError:
                time.sleep(0.1)
        else:
            raise TimeoutError("The temporary QMD process did not start")
        client = http.client.HTTPConnection(address, port, timeout=2)
        client.request(
            "POST",
            "/mcp",
            json.dumps({"jsonrpc": "2.0", "method": "tools/list", "id": 1}),
            {
                "Content-Type": "application/json",
                "Accept": "application/json, text/event-stream",
            },
        )
        response = client.getresponse()
        assert response.status == 200
        body = response.read()
        if response.getheader("Content-Type", "").startswith("text/event-stream"):
            body = next(
                line[5:].strip()
                for line in body.splitlines()
                if line.startswith(b"data:")
            )
        tools = json.loads(body)["result"]["tools"]
        client.close()
        assert {"get", "query", "status"} <= {tool["name"] for tool in tools}
    finally:
        process.terminate()
        process.communicate(timeout=10)
    assert process.returncode == 0
    print("Checked", address, "health, MCP tool listing and graceful exit.")


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument(
        "--qmd", type=Path, help="Pinned executable for an optional local HTTP test"
    )
    args = parser.parse_args()
    with tempfile.TemporaryDirectory(prefix="empty home ") as folder:
        root = Path(folder).resolve()
        check(root)
        if args.qmd:
            transport(root, args.qmd.resolve(strict=True), "127.0.0.1", socket.AF_INET)
            transport(root, args.qmd.resolve(strict=True), "::1", socket.AF_INET6)
