"""Run with Python 3.11+ and Nix. Pass --clients to probe installed CLIs."""

import argparse
import json
import os
from pathlib import Path
import subprocess
import tempfile
import tomllib


ROOT = Path(__file__).resolve().parent
SKILLS = {"deslop", "environment", "handoff", "tldr", "lean", "git-workflow", "native-debug", "mlir", "second-opinion", "source-review", "pull-request"}
ROLES = {
    "coder", "explorer", "extractor", "patcher", "researcher", "reviewer", "verifier",
    "worker", "design-critic", "ui-operator", "nix-doctor", "infra-scout",
}
INSPECT = {"explorer", "extractor", "researcher", "reviewer", "design-critic", "infra-scout"}
DESIRED = ".config/setup/desired/"
SAMPLE = """
    servers = {
      docs = { url = "http://127.0.0.1:1/mcp"; bearerTokenEnvVar = "DOCS_TOKEN"; };
      sample = { command = "true"; args = [ "two words" ]; envVars = [ "EXAMPLE_VAR" ]; };
    };
    preferences = {
      codex = { model_reasoning_effort = "high"; agents.max_depth = 2; };
      claude = { env.EXAMPLE_FLAG = "yes"; includeCoAuthoredBy = false; };
    };
"""
INSTRUCTIONS = {
    ".codex/AGENTS.md", ".claude/CLAUDE.md", ".cursor/rules/working-agreement.mdc",
    ".config/opencode/AGENTS.md", ".pi/agent/AGENTS.md",
}


def render(extra="", invalid=False):
    expr = """import ./. {
      pkgs = { codex = "codex"; opencode = "opencode"; pi-coding-agent = "pi"; };
      %s
    }""" % extra
    result = subprocess.run(
        ["nix", "--extra-experimental-features", "nix-command", "eval", "--impure", "--json", "--expr", expr],
        cwd=ROOT, capture_output=True, text=True, timeout=30,
    )
    if invalid:
        assert result.returncode and "assertion" in result.stderr, result.stderr
        return
    assert result.returncode == 0, result.stderr
    return json.loads(result.stdout)


def check_render():
    profile = render()
    assert profile["packages"] == ["codex", "opencode", "pi"]
    files = profile["files"]
    assert files == render()["files"]
    trusted = render('trusted = true; packageNames = []; tools = [ "uv" "fd" "fd" ];')
    assert trusted["packages"] == []
    inventory = ".config/agents/environment.md"
    assert trusted["files"][inventory].splitlines()[-2:] == ["- `fd`", "- `uv`"]
    assert {k for k in files if files[k] != trusted["files"][k]} == INSTRUCTIONS | {inventory}
    expected = INSTRUCTIONS | {inventory} | {
        DESIRED + name for name in ("codex.toml", "claude.json", "claude-mcp.json")
    }
    default = tomllib.loads(files[DESIRED + "codex.toml"])
    assert default == {"agents": {"max_depth": 2}}
    assert json.loads(files[DESIRED + "claude-mcp.json"]) == {"mcpServers": {}}
    sample = render(SAMPLE)["files"]
    cfg = tomllib.loads(sample[DESIRED + "codex.toml"])
    assert cfg["model_reasoning_effort"] == "high"
    assert cfg["mcp_servers"]["docs"]["bearer_token_env_var"] == "DOCS_TOKEN"
    assert cfg["mcp_servers"]["sample"]["env_vars"] == ["EXAMPLE_VAR"]
    assert cfg["mcp_servers"]["sample"]["args"] == ["two words"]
    assert json.loads(sample[DESIRED + "claude.json"]) == {
        "env": {"CLAUDE_CODE_MAX_SUBAGENT_SPAWN_DEPTH": "2", "EXAMPLE_FLAG": "yes"},
        "includeCoAuthoredBy": False,
    }
    servers = json.loads(sample[DESIRED + "claude-mcp.json"])["mcpServers"]
    assert servers["docs"]["headers"] == {"Authorization": "Bearer ${DOCS_TOKEN}"}
    assert servers["sample"]["env"] == {"EXAMPLE_VAR": "${EXAMPLE_VAR}"}
    assert servers["sample"]["type"] == "stdio" and servers["docs"]["type"] == "http"
    nested = render('preferences.codex = { agents.max_depth = 1; "dotted.key" = [ { a = true; } ]; };')
    assert tomllib.loads(nested["files"][DESIRED + "codex.toml"]) == {
        "agents": {"max_depth": 1}, "dotted.key": [{"a": True}],
    }
    for bad in [
        'servers.bad = { command = "true"; url = "https://example.org"; };',
        'servers.bad = { url = "https://user@example.org"; };',
        'servers.bad = { command = "true"; envVars = [ "bad variable" ]; };',
        'servers.bad = { url = "http://example.org"; };',
        'preferences.claude.mcpServers = {};',
    ]:
        render(bad, invalid=True)
    for path in INSTRUCTIONS:
        assert "Leave changes uncommitted" in files[path]
        assert "focused local commit" in trusted["files"][path]
        for content in (files[path], trusted["files"][path]):
            assert (ROOT / "common.md").read_text() in content
    assert files[".cursor/rules/working-agreement.mdc"].startswith("---\nalwaysApply: true\n---\n")
    for name in SKILLS:
        for directory in (".agents", ".claude"):
            path = f"{directory}/skills/{name}/SKILL.md"
            expected.add(path)
            assert files[path] == (ROOT / "skills" / name / "SKILL.md").read_text()
    for name in ROLES:
        path = f".codex/agents/{name}.toml"
        expected.add(path)
        role = tomllib.loads(files[path])
        assert role["name"] == name
        assert ("Do not delegate." in role["developer_instructions"]) == (name != "worker")
        assert ("disallowedTools: Agent" in files[f".claude/agents/{name}.md"]) == (name != "worker")
        assert (role.get("sandbox_mode") == "read-only") == (name in INSPECT)
        for directory, restriction in [
            (".claude", "tools: Read"), (".cursor", "readonly: true"),
            (".config/opencode", "permissions:"),
        ]:
            path = f"{directory}/agents/{name}.md"
            expected.add(path)
            _, header, prompt = files[path].split("---\n")
            assert (restriction in header) == (name in INSPECT)
            assert role["description"] in header and prompt.strip() == role["developer_instructions"]
    assert set(files) == expected
    for bad in ['trusted = "yes";', 'tools = [ "git\nnew instruction" ];', "opencodeMajor = 3;"]:
        render(bad, invalid=True)
    print(f"Checked {len(files)} paths, trust selection, role restrictions, inventory and invalid inputs.")


def check_clients(root):
    home = root / "home"
    workspace = root / "workspace"
    workspace.mkdir()
    files = render("opencodeMajor = 1;")["files"]
    for relative, content in files.items():
        path = home / relative
        path.parent.mkdir(exist_ok=True, parents=True)
        with path.open("x") as output:
            output.write(content)
    env = {
        "PATH": os.environ["PATH"], "HOME": str(home),
        "XDG_CONFIG_HOME": str(home / ".config"), "XDG_DATA_HOME": str(home / ".local/share"),
        "XDG_STATE_HOME": str(home / ".local/state"), "XDG_CACHE_HOME": str(home / ".cache"),
        "CODEX_HOME": str(home / ".codex"), "CLAUDE_CONFIG_DIR": str(home / ".claude"),
        "CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC": "1", "ANTHROPIC_BASE_URL": "http://127.0.0.1:1",
        "OPENCODE_DISABLE_MODELS_FETCH": "true", "OPENCODE_DISABLE_AUTOUPDATE": "true",
        "PI_CODING_AGENT_DIR": str(home / ".pi/agent"),
    }

    def run(*command, requests=()):
        # Some CLI runtimes exit before a pipe drains. Capture the complete reply on disk.
        with tempfile.TemporaryFile(mode="w+") as output:
            result = subprocess.run(
                command, env=env, cwd=workspace, stdout=output, stderr=subprocess.PIPE, text=True,
                timeout=30, input="".join(json.dumps(item) + "\n" for item in requests),
            )
            assert result.returncode == 0, (command, result.stderr)
            output.seek(0)
            return output.read()

    prompt = json.loads(run("codex", "debug", "prompt-input"))
    catalog = json.dumps([entry["tools"] for entry in prompt if "tools" in entry])
    for name in ROLES:
        assert tomllib.loads(files[f".codex/agents/{name}.toml"])["description"] in catalog
    assert "# Working agreement" in json.dumps(prompt)
    assert all(f"/{name}/SKILL.md" in json.dumps(prompt) for name in SKILLS)
    print("Codex prompt includes the instructions, roles and skills.")

    sample = render(SAMPLE)["files"]
    with (home / ".codex/config.toml").open("x") as config:
        config.write(sample[DESIRED + "codex.toml"])
    listing = json.loads(run("codex", "mcp", "list", "--json"))
    assert {"docs", "sample"} <= {server["name"] for server in listing}
    print("Codex recognizes both MCP transports.")
    stream = run(
        "claude", "--print", "--output-format", "stream-json", "--input-format", "stream-json",
        "--verbose", "--strict-mcp-config", "--mcp-config", sample[DESIRED + "claude-mcp.json"],
        "--settings", sample[DESIRED + "claude.json"],
        requests=[
            {"type": "control_request", "request_id": "init", "request": {"subtype": "initialize"}},
            {"type": "control_request", "request_id": "probe", "request": {"subtype": "mcp_status"}},
        ],
    )
    init = next(item["response"]["response"] for item in map(json.loads, stream.splitlines())
                if item["type"] == "control_response" and item["response"]["request_id"] == "init")
    assert ROLES <= {role["name"] for role in init["agents"]}
    assert SKILLS <= {cmd["name"] for cmd in init["commands"]}
    status = next(item["response"]["response"] for item in map(json.loads, stream.splitlines())
                  if item["type"] == "control_response" and item["response"]["request_id"] == "probe")
    assert {s["name"]: s["transport"] for s in status["mcpServers"]} == {"docs": "http", "sample": "stdio"}
    print("Claude Code lists the roles, skills and both MCP transports.")

    assert run("opencode", "--version").strip().startswith("1."), "This probe targets OpenCode 1.x."
    reviewer = json.loads(run("opencode", "debug", "agent", "reviewer"))
    assert reviewer["mode"] == "subagent"
    assert {"edit", "bash", "task"} <= {
        rule["permission"] for rule in reviewer["permission"] if rule["action"] == "deny"
    }
    assert SKILLS <= {skill["name"] for skill in json.loads(run("opencode", "debug", "skill"))}
    print("OpenCode 1 lists the skills and resolves reviewer restrictions.")

    rpc = run("pi", "--mode", "rpc", "--no-session", requests=[{"type": "get_commands"}])
    commands = json.loads(rpc)["data"]["commands"]
    assert {f"skill:{name}" for name in SKILLS} <= {cmd["name"] for cmd in commands}
    print("Pi lists the skill commands.")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--clients", action="store_true")
    args = parser.parse_args()
    if not __debug__:
        raise SystemExit("Run with Python assertions enabled.")
    check_render()
    if args.clients:
        with tempfile.TemporaryDirectory(prefix="agent checks ") as directory:
            check_clients(Path(directory))
