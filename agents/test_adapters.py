"""Check adapter output. --clients exercises local CLIs against disposable MCP fixtures."""

import argparse
import json
import os
import shlex
import subprocess
import sys
import tempfile
import threading
import tomllib
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

ROOT = Path(__file__).resolve().parent
SAMPLE = r'''{
  plain = { command = "sample-index"; };
  public = { url = "https://example.org/mcp"; };
  local-index = {
    command = "sample-index";
    args = [ "two words" "line\nbreak" "quote\"" ];
    envVars = [ "INDEX_DIR" ];
  };
  docs = { url = "https://example.org/docs"; bearerTokenEnvVar = "DOCS_TOKEN"; };
}'''
DESIRED = ".config/setup/desired/"
INDEX = ".config/agents/clients.json"


def render(servers=SAMPLE, major=2, invalid=False):
    expr = f'''import ./adapters.nix {{
      shared = "Shared agreement"; delegation = " and roles";
      servers = {servers}; opencodeMajor = {major};
    }}'''
    result = subprocess.run(
        ["nix", "--extra-experimental-features", "nix-command", "eval", "--impure", "--json", "--expr", expr],
        cwd=ROOT, capture_output=True, text=True, timeout=30, check=False,
    )
    if invalid:
        assert result.returncode and "assertion" in result.stderr, result.stderr
        return
    assert result.returncode == 0, result.stderr
    return json.loads(result.stdout)


def records(output, client):
    preview = output["clients"][client]["mcp"]
    data = output["files"][preview]
    if preview.endswith(".toml"):
        return tomllib.loads(data)["mcp_servers"]
    key = {"vscode": "servers", "zed": "context_servers", "opencode": "mcp"}.get(client, "mcpServers")
    return json.loads(data)[key]


def check():
    output = render()
    assert output == render()
    files, clients = output["files"], output["clients"]
    registry = json.loads((ROOT.parent / "harnesses/registry.json").read_text())
    assert set(clients) == set(registry)
    assert json.loads(files[INDEX]) == clients
    assert "cursor-cli" not in clients and {"cursor", "grok-build"} <= set(clients)
    assert clients["antigravity"] == clients["antigravity-cli"]
    assert all(not Path(path).is_absolute() and ".." not in Path(path).parts for path in files)
    assert all(path == INDEX or path.endswith(".md") or path.startswith(DESIRED) for path in files)
    assert {p for p in files if p.endswith(".md")} == {
        ".config/setup/templates/vscode/.github/copilot-instructions.md",
        ".config/setup/templates/cursor/AGENTS.md", ".copilot/copilot-instructions.md",
        ".gemini/GEMINI.md", ".config/zed/AGENTS.md", ".kimi-code/AGENTS.md",
        ".config/devin/AGENTS.md", ".grok/AGENTS.md",
    }
    empty = render("{}")
    for key, client in clients.items():
        assert client["mcp"].startswith(DESIRED) and client["target"] not in files
        assert client["limitations"] and client["scope"] in {"user", "project"}
        assert (client["scope"] == "project") == client["guidance"].startswith(".config/setup/templates/")
        if key not in {"codex", "claude-code", "opencode", "pi-coding-agent"}:
            assert files[client["guidance"]].startswith("Shared agreement and roles")
        if key in {"codex", "claude-code"}:
            assert client["mcp"] not in files
            continue
        full, blank = records(output, key), records(empty, key)
        if key == "opencode":
            full, blank = full["servers"], blank["servers"]
        assert blank == {} and empty["clients"][key]["omitted"] == {}
        assert set(full) | set(client["omitted"]) == {"plain", "local-index", "docs", "public"}
        assert not full.keys() & client["omitted"].keys()
        assert client["status"] == ("partial" if client["omitted"] else "preview")
        assert all(client["omitted"].values())
        assert set(full["plain"]) <= {"command", "args", "type", "environment"}
        assert set(full["public"]) <= {"url", "type", "serverUrl", "httpUrl"}
        if key in {"zed", "antigravity", "antigravity-cli"}:
            assert set(client["omitted"]) == {"docs", "local-index"}
            assert "DOCS_TOKEN" not in json.dumps(full)
            assert "INDEX_DIR" not in json.dumps(full)
        elif key == "kimi":
            assert set(client["omitted"]) == {"local-index"}
            assert full["docs"] == {"url": "https://example.org/docs", "bearerTokenEnvVar": "DOCS_TOKEN"}
        else:
            assert client["omitted"] == {}
            local, docs = full["local-index"], full["docs"]
            ref = "${%s}"
            if key in {"vscode", "cursor", "devin"}:
                ref = "${env:%s}"
            if key == "opencode":
                ref = "{env:%s}"
                assert docs["oauth"] is False and docs["type"] == "remote"
                assert local["type"] == "local" and local["command"][0] == "sample-index"
                args, env = local["command"][1:], local["environment"]
            else:
                args, env = local["args"], local["env"]
            assert args == ["two words", "line\nbreak", 'quote"']
            assert env == {"INDEX_DIR": ref % "INDEX_DIR"}
            assert docs["headers"] == {"Authorization": "Bearer " + ref % "DOCS_TOKEN"}
        url_key = {"gemini-cli": "httpUrl", "antigravity": "serverUrl", "antigravity-cli": "serverUrl"}
        assert full["public"][url_key.get(key, "url")] == "https://example.org/mcp"
    assert records(output, "copilot")["plain"]["type"] == "local"
    assert records(output, "vscode")["plain"]["type"] == "stdio"
    assert records(render(major=1), "opencode") == records(output, "opencode")["servers"]
    collision = render('{ a-b.command = "true"; a_b.command = "true"; other.command = "true"; }')
    assert set(records(collision, "pi-coding-agent")) == {"other"}
    assert set(collision["clients"]["pi-coding-agent"]["omitted"]) == {"a-b", "a_b"}
    pinned = render('{ nixos = { command = "mcp-nixos"; protocol = "2026-07-28"; }; }')
    assert records(pinned, "opencode")["servers"]["nixos"]["protocol"] == "2026-07-28"
    v1_raw = render('{ nixos = { command = "mcp-nixos"; protocol = "2026-07-28"; }; }', major=1)["files"][".config/setup/desired/opencode-mcp.json"]
    assert "protocol" not in json.loads(v1_raw)["mcp"]["nixos"]
    for key in ("gemini-cli", "zed", "pi-coding-agent"):
        assert "protocol" not in records(pinned, key)["nixos"], key
    for invalid in [
        '{ bad = { command = "x"; envVars = [ "not valid" ]; }; }',
        '{ bad = { command = "x"; env.API_KEY = "literal"; }; }',
        '{ bad = { command = "x"; protocol = "bogus"; }; }',
        '{ bad.url = "https://example.org/?token=literal"; }',
        '{ bad = { url = "https://example.org"; bearerToken = "literal"; }; }',
        '{ bad = { command = "x"; url = "https://example.org"; }; }',
    ]:
        render(invalid, invalid=True)
    render(major=3, invalid=True)
    # Claude Code, Codex and Grok run a header command. Other clients start the local bridge.
    signed = render('''let routes = (import ../integrations/cli-auth.nix).servers;
        in routes // { sample = routes.huggingface; }''')
    grok = records(signed, "grok-build")
    assert grok["sample"] == grok["huggingface"]
    names = {name for name, entry in grok.items() if "headers_helper" in entry}
    for key in set(clients) - {"codex", "claude-code", "grok-build"}:
        servers = records(signed, key)
        if key == "opencode":
            servers = servers["servers"]
        assert {name for name, entry in servers.items() if "command" in entry} == names
        for name in names:
            entry = servers[name]
            command = entry["command"]
            command = command if isinstance(command, list) else [command, *entry.get("args", [])]
            canonical = "huggingface" if name == "sample" else name
            assert command == ["setup", "agents", "mcp-proxy", canonical], (key, entry)
            assert "url" not in entry and "headers" not in entry and "Authorization" not in json.dumps(entry)
    for name, target in [
        ("github", "huggingface"), ("google-drive", "google-docs"),
        ("cloud-run", "cloud-storage"), ("cloudflare", "github"),
        ("1password", "huggingface"), ("wolfram", "google-drive"),
    ]:
        render(f'{{ "{name}" = (import ../integrations/cli-auth.nix).servers.{target}; }}', invalid=True)
    print(f"Checked routes for {len(clients)} clients, both OpenCode formats, credential omissions and invalid inputs.")


def reply(message):
    if "id" not in message:
        return None
    if message["method"] == "initialize":
        result = {
            "protocolVersion": message["params"]["protocolVersion"],
            "serverInfo": {"name": "fixture", "version": "1"},
            "capabilities": {"tools": {}},
        }
    elif message["method"] == "ping":
        result = {}
    elif message["method"] == "tools/list":
        result = {"tools": [{"name": "probe", "description": "Fixture", "inputSchema": {"type": "object"}}]}
    else:
        return {"jsonrpc": "2.0", "id": message["id"], "error": {"code": -32601, "message": "Unknown method"}}
    return {"jsonrpc": "2.0", "id": message["id"], "result": result}


class Fixture(BaseHTTPRequestHandler):
    def log_message(self, *_):
        pass

    def do_POST(self):
        if self.headers.get("Authorization") != "Bearer fixture-only":
            self.send_error(403)
            return
        message = json.loads(self.rfile.read(int(self.headers["Content-Length"])))
        self.server.methods.add(message["method"])
        response = reply(message)
        body = b"" if response is None else json.dumps(response).encode()
        self.send_response(202 if response is None else 200)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)


def clients_check(root, server):
    # Only the fixture sees these markers. No provider credentials or real settings are inherited.
    home, workspace = root / "home", root / "workspace"
    workspace.mkdir()
    launch = root / "sample-index"
    launch.write_text(f'#!/bin/sh\nexec python3 {shlex.quote(str(Path(__file__).resolve()))} --stdio "$@"\n')
    launch.chmod(0o700)
    env = {
        "PATH": f"{root}{os.pathsep}{os.environ['PATH']}", "HOME": str(home), "NO_COLOR": "1",
        "XDG_CONFIG_HOME": str(home / ".config"), "XDG_CACHE_HOME": str(home / ".cache"),
        "XDG_DATA_HOME": str(home / ".local/share"), "XDG_STATE_HOME": str(home / ".local/state"),
        "HTTP_PROXY": "http://127.0.0.1:1", "HTTPS_PROXY": "http://127.0.0.1:1", "NO_PROXY": "127.0.0.1",
        "PI_OFFLINE": "1", "PI_CODING_AGENT_DIR": str(home / ".pi/agent"),
        "OPENCODE_DISABLE_MODELS_FETCH": "true", "OPENCODE_DISABLE_AUTOUPDATE": "true",
        "OPENCODE_DISABLE_DEFAULT_PLUGINS": "true", "GEMINI_CLI_DISABLE_AUTO_UPDATE": "1",
        "INDEX_DIR": "fixture dir", "DOCS_TOKEN": "fixture-only",
    }

    def run(*args):
        result = subprocess.run(args, cwd=workspace, env=env, capture_output=True, text=True, timeout=30, check=False)
        assert result.returncode == 0, (args, result.stdout[-600:], result.stderr[-600:])
        return result.stdout + result.stderr

    major = int(run("opencode", "--version").strip().split(".")[0])
    output = render(f'''{{
      local-index = {{ command = "sample-index"; args = [ "two words" ]; envVars = [ "INDEX_DIR" ]; }};
      docs = {{ url = "http://127.0.0.1:{server.server_port}/mcp"; bearerTokenEnvVar = "DOCS_TOKEN"; }};
    }}''', major)
    for key in ("pi-coding-agent", "opencode", "gemini-cli"):
        client = output["clients"][key]
        target = home / client["target"]
        target.parent.mkdir(parents=True, exist_ok=True)
        with target.open("x") as file:
            file.write(output["files"][client["mcp"]])
    resolved = json.loads(run("opencode", "debug", "config"))["mcp"]
    if major == 2:
        resolved = resolved["servers"]
    assert resolved["docs"]["headers"]["Authorization"] in {"***", "Bearer fixture-only"}
    assert resolved["local-index"]["environment"]["INDEX_DIR"] == "fixture dir"
    print(f"OpenCode {major}.x parsed its configuration and resolved the command environment.")
    for executable in ("opencode", "pi", "gemini"):
        command = (executable, "mcp", "list")
        marker = home / "stdio-ok"
        marker.unlink(missing_ok=True)
        server.methods.clear()
        if executable == "gemini":
            # Scope trust to the empty temporary fixture. Never touch the user's trust database.
            with (home / ".gemini/trustedFolders.json").open("x") as trust:
                json.dump({str(workspace.resolve()): "TRUST_FOLDER"}, trust)
        listing = run(*command)
        assert "local-index" in listing and "docs" in listing, (command, listing[-800:])
        probe = "ping" if executable == "gemini" else "tools/list"
        assert marker.exists() and {"initialize", probe} <= server.methods, (command, server.methods, listing[-800:])
        print(f"{command[0]} connected to stdio and loopback HTTP with fixture credentials.")


if __name__ == "__main__":
    if not __debug__:
        raise SystemExit("Run with Python assertions enabled.")
    if sys.argv[1:2] == ["--stdio"]:
        assert sys.argv[2:] == ["two words"] and os.environ["INDEX_DIR"] == "fixture dir"
        for line in sys.stdin:
            message = json.loads(line)
            if message["method"] in {"tools/list", "ping"}:
                (Path.home() / "stdio-ok").touch()
            response = reply(message)
            if response is not None:
                print(json.dumps(response), flush=True)
        raise SystemExit
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--clients", action="store_true")
    args = parser.parse_args()
    check()
    if args.clients:
        with tempfile.TemporaryDirectory(prefix="adapter checks ") as directory, \
                ThreadingHTTPServer(("127.0.0.1", 0), Fixture) as server:
            server.methods = set()
            threading.Thread(target=server.serve_forever, daemon=True).start()
            try:
                clients_check(Path(directory), server)
            finally:
                server.shutdown()
