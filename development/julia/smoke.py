"""Exercise the real server with a synthetic project and an isolated home."""

import json
import os
import signal
import subprocess
import sys
import tempfile
from pathlib import Path


def send(server, **data):
    body = json.dumps({"jsonrpc": "2.0", **data}).encode()
    server.stdin.write(f"Content-Length: {len(body)}\r\n\r\n".encode() + body)
    server.stdin.flush()


def response(server, request_id):
    while True:
        headers = {}
        while (line := server.stdout.readline()) != b"\r\n":
            if not line:
                raise RuntimeError("Julia language server closed before replying")
            key, value = line.decode().split(":", 1)
            headers[key.lower()] = value.strip()
        data = json.loads(server.stdout.read(int(headers["content-length"])))
        if "id" not in data:
            continue
        if data.get("method") == "workspace/configuration":
            # Verify local source analysis without background dependency indexing.
            send(
                server,
                id=data["id"],
                result=[
                    False
                    if key["section"]
                    in {"julia.symbolCacheDownload", "julia.enableDynamicIndexing"}
                    else None
                    for key in data["params"]["items"]
                ],
            )
            continue
        assert data["id"] == request_id and "result" in data, data
        return data["result"]


def timed_out(*_):
    raise TimeoutError("Julia language server failed to answer in time")


with tempfile.TemporaryDirectory() as folder:
    home = Path(folder).resolve()
    root = home / "example project"
    root.mkdir()
    (root / "Project.toml").write_text("[deps]\n")
    source = root / "example.jl"
    config = home / ".julia/config"
    config.mkdir(parents=True)
    (config / "startup.jl").write_text('error("startup file must be skipped")\n')
    env = {
        "HOME": str(home),
        "PATH": os.environ["PATH"],
        "TMPDIR": str(home),
        "JULIA_LOAD_PATH": "/missing",
        "JULIA_NUM_THREADS": "1",
        "JULIA_NUM_PRECOMPILE_TASKS": "1",
        "OPENBLAS_NUM_THREADS": "1",
    }
    signal.signal(signal.SIGALRM, timed_out)
    signal.alarm(120)
    with subprocess.Popen(
        [sys.argv[1]], cwd=root, env=env, stdin=subprocess.PIPE, stdout=subprocess.PIPE
    ) as server:
        try:
            send(
                server,
                id=1,
                method="initialize",
                params={
                    "processId": None,
                    "rootUri": root.as_uri(),
                    "capabilities": {"workspace": {"configuration": True}},
                },
            )
            assert response(server, 1)["capabilities"]["documentSymbolProvider"]
            send(server, method="initialized", params={})
            doc = {"uri": source.as_uri()}
            send(
                server,
                method="textDocument/didOpen",
                params={
                    "textDocument": {
                        **doc,
                        "version": 1,
                        "languageId": "julia",
                        "text": "function double(x)\n    2x\nend\n",
                    }
                },
            )
            send(
                server,
                id=2,
                method="textDocument/documentSymbol",
                params={"textDocument": doc},
            )
            symbols = response(server, 2)
            assert any(s["name"].startswith("double") for s in symbols), symbols
            send(server, id=3, method="shutdown", params=None)
            assert response(server, 3) is None
            send(server, method="exit", params=None)
            assert server.wait(timeout=10) == 0
        finally:
            if server.poll() is None:
                server.kill()
    signal.alarm(0)
    assert not any(home.rglob("*.ji")), "The Nix cache did not cover all module images"
    assert not (home / ".julia/registries").exists()
    assert not (home / ".julia/packages").exists()
    assert not (root / "Manifest.toml").exists()
    print(
        "Julia LSP initialized, resolved a symbol and exited without a user installation"
    )
