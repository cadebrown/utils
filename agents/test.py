"""Run with Python 3.11+ and Nix. Pass --clients to probe installed CLIs."""

import argparse
import json
import os
from pathlib import Path
import subprocess
import tempfile
import tomllib


ROOT = Path(__file__).resolve().parent
SKILLS = {
    "orders-and-delivery", "personal-media", "finance-review", "home-services",
    "studio-workflows", "forge-operations", "cloudflare-operations", "provider-access",
    "binary-inspection", "concurrency-debug", "performance-tracing", "compiler-development",
    "gpu-kernels", "blender-live", "media-delivery", "mathematical-workbench",
    "scientific-simulation", "property-testing", "web-delivery", "diagrams-and-data",
    "language-tooling", "interactive-systems",
    "agent-usage", "tool-routing", "browser-workflow", "capture-eval", "delegate", "desktop-control",
    "domain-modeling", "explain-results", "long-running-work", "research",
    "runtime-tools", "scientific-review", "deslop", "environment", "handoff", "tldr", "lean", "git-workflow", "native-debug", "mlir", "second-opinion", "source-review", "pull-request",
}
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


def check_cli_auth():
    hosts = {
        "github": "https://api.githubcopilot.com/mcp/",
        "google-cloud": "https://run.googleapis.com/mcp",
        "huggingface": "https://huggingface.co/mcp",
    }
    entries = "".join(f'{k} = {{ url = "{u}"; cliAuth = "{k}"; }};' for k, u in hosts.items())
    files = render(f"servers = {{ {entries} }};")["files"]
    claude = json.loads(files[DESIRED + "claude-mcp.json"])["mcpServers"]
    codex = tomllib.loads(files[DESIRED + "codex.toml"])["mcp_servers"]
    with tempfile.TemporaryDirectory() as directory:
        fake = Path(directory)
        scripts = {
            "gh": 'test -z "$SIGNED_OUT" || exit 1\necho synthetic-gh',
            "gcloud": 'test -z "$SIGNED_OUT" || exit 1\necho synthetic-gcloud',
            "hf": 'test -z "$SIGNED_OUT" || exit 1\necho synthetic-hf',
        }
        for name, body in scripts.items():
            (fake / name).write_text(f"#!/bin/sh\n{body}\n")
            (fake / name).chmod(0o700)
        env = {"PATH": f"{fake}{os.pathsep}{os.environ['PATH']}", "HOME": directory}
        for name, token in (("github", "gh"), ("google-cloud", "gcloud"), ("huggingface", "hf")):
            helper = claude[name]["headersHelper"]
            assert claude[name] == {"type": "http", "url": hosts[name], "headersHelper": helper}
            assert codex[name] == {"url": hosts[name], "http_headers_helper": helper}
            # Claude Code stops a helper after ten seconds.
            out = subprocess.run(["sh", "-c", helper], env=env, capture_output=True, text=True, timeout=9)
            assert json.loads(out.stdout) == {"Authorization": f"Bearer synthetic-{token}"}, (name, out)
            out = subprocess.run(["sh", "-c", helper], env=env | {"SIGNED_OUT": "1"},
                                 capture_output=True, text=True, timeout=9)
            assert out.stdout == "" and out.stderr == "", (name, out)
    for bad in (
        'url = "https://example.org/mcp"; cliAuth = "github";',
        'url = "https://api.githubcopilot.com.example.org/mcp"; cliAuth = "github";',
        'url = "https://example.org/run.googleapis.com/mcp"; cliAuth = "google-cloud";',
        'url = "http://localhost/mcp"; cliAuth = "huggingface";',
        'url = "https://huggingface.co/mcp"; cliAuth = "unknown";',
        'url = "https://huggingface.co/mcp"; cliAuth = "huggingface"; bearerTokenEnvVar = "HF_TOKEN";',
        'command = "sample"; cliAuth = "github";',
    ):
        render(f"servers.bad = {{ {bad} }};", invalid=True)


def check_render():
    pi = render('preferences.pi.shellPath = "/example/bin/bash";')["files"]
    assert json.loads(pi[DESIRED + "pi.json"]) == {"shellPath": "/example/bin/bash"}
    for theme in ("system", "dark", "light"):
        args = f'preferences.pi = {{ shellPath = "/example/bin/bash"; theme = "{theme}"; }};'
        desired = json.loads(render(args)["files"][DESIRED + "pi.json"])
        assert desired == {"shellPath": "/example/bin/bash", "theme": theme}
    render('preferences.pi = { shellPath = "/example/bin/bash"; theme = "missing-theme"; };', invalid=True)
    render('preferences.pi.shellPath = "/example/bin/fish";', invalid=True)
    render('preferences.pi.unknown = "unsupported";', invalid=True)
    for trust in ("ask", "never", "always"):
        args = f'''trusted = true; preferences.pi = {{
          shellPath = "/example/bin/bash"; defaultProvider = "example"; defaultModel = "model";
          defaultThinkingLevel = "high"; defaultProjectTrust = "{trust}";
          terminal.showTerminalProgress = true;
        }};'''
        desired = json.loads(render(args)["files"][DESIRED + "pi.json"])
        assert desired == {
            "shellPath": "/example/bin/bash", "defaultProvider": "example", "defaultModel": "model",
            "defaultThinkingLevel": "high", "defaultProjectTrust": trust,
            "terminal": {"showTerminalProgress": True},
        }
    for level in ("off", "minimal", "low", "medium", "high", "xhigh", "max"):
        desired = json.loads(render(f'preferences.pi = {{ shellPath = "/example/bin/bash"; defaultThinkingLevel = "{level}"; }};')["files"][DESIRED + "pi.json"])
        assert desired["defaultThinkingLevel"] == level
    for bad in (
        'defaultProvider = "example";', 'defaultModel = "model";',
        'defaultProvider = ""; defaultModel = "model";',
        'defaultProvider = "example"; defaultModel = 4;',
        'defaultThinkingLevel = "extreme";', 'defaultThinkingLevel = 1;',
        'defaultProjectTrust = "always";', 'defaultProjectTrust = "sometimes";',
        'terminal.showTerminalProgress = "true";', 'terminal.unknown = true;',
        'terminal = true;',
    ):
        render(f'preferences.pi = {{ shellPath = "/example/bin/bash"; {bad} }};', invalid=True)
    for trust in ("ask", "never"):
        render(f'preferences.pi = {{ shellPath = "/example/bin/bash"; defaultProjectTrust = "{trust}"; }};')
    profile = render()
    assert profile["packages"] == ["codex", "opencode", "pi"]
    files = profile["files"]
    assert files == render()["files"]
    trusted = render('trusted = true; packageNames = []; tools = [ "uv" "fd" "fd" ];')
    assert trusted["packages"] == []
    inventory = ".config/agents/environment.md"
    registry_path = ".config/agents/clients.json"
    catalog_path = ".config/agents/catalog.json"
    clients = json.loads(files[registry_path])
    assert set(clients) == set(json.loads((ROOT.parent / "harnesses/registry.json").read_text()))
    instructions = INSTRUCTIONS | {row["guidance"] for row in clients.values()}
    for path in instructions:
        for variant in (files, trusted["files"]):
            assert "Keep ordinary work in the current conversation and checkout" in variant[path], path
            assert "persistent tracking goal only when the user explicitly requests that action" in variant[path], path
            assert "Use internal subagents for parallel work" in variant[path], path
            assert "Stream output and errors there" in variant[path], path
            assert "Prefer an installed CLI" in variant[path], path
            assert "tool-routing" in variant[path], path
            assert "Selected CLI routes" not in variant[path], path
    selected = render('tools = [ "google-cloud-sdk" "gwscli" "gh" "gh" ];')["files"]
    for path in instructions:
        for route in ("GitHub gh", "Workspace gwscli", "Google Cloud gcloud / bq"):
            assert selected[path].count(route) == 1, path
        assert "Cloudflare cf" not in selected[path], path
    assert "tool-routing" not in render('excludedSkills = [ "tool-routing" ];')["files"][".codex/AGENTS.md"]
    previews = {row["mcp"] for row in clients.values()}
    catalog = json.loads(trusted["files"][catalog_path])
    assert catalog["schemaVersion"] == 1
    sections = catalog["sections"]
    assert set(sections["skills"]) == SKILLS
    assert set(sections["roles"]) == ROLES
    assert set(sections["clients"]) == set(clients)
    assert sections["tools"] == {"uv": "profile selection", "fd": "profile selection"}
    assert trusted["files"][inventory].splitlines()[-2:] == [
        "- `fd` — profile selection", "- `uv` — profile selection",
    ]
    assert {k for k in files if files[k] != trusted["files"][k]} == instructions | {inventory, catalog_path}
    expected = instructions | previews | {inventory, registry_path, catalog_path} | {
        DESIRED + name for name in ("codex.toml", "codex-hooks.json", "claude.json", "claude-mcp.json")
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
    scoped = render(SAMPLE + """
      roleSettings.coder = { model = "demo-model"; effort = "medium"; servers = [ "sample" ]; };
      excludedSkills = [ "lean" ];
      skillRoots = [ ".gemini" ];
      extraContext = "Preview signed-in integrations.";
    """)["files"]
    assert ".gemini/skills/deslop/SKILL.md" in scoped
    assert not any("/skills/lean/" in name or name.startswith(".agents/skills/") for name in scoped)
    role = tomllib.loads(scoped[".codex/agents/coder.toml"])
    assert role["model"] == "demo-model" and role["model_reasoning_effort"] == "medium"
    assert role["mcp_servers"] == {"docs": {"enabled": False}}
    events = render(SAMPLE + 'events = { record = true; notify = true; };')["files"]
    for client in ("codex", "claude"):
        hook = json.loads(events[DESIRED + client + "-hooks.json"])["hooks"]
        assert hook["Stop"][0]["hooks"][0]["command"] == f"setup agents event {client} --record --notify"
        if client == "claude":
            assert json.loads(events[DESIRED + "claude.json"])["hooks"] == hook
    disabled = render('events = { notify = false; record = false; };')["files"]
    assert disabled == files
    assert json.loads(disabled[DESIRED + "codex-hooks.json"]) == {}
    render('preferences.claude.hooks.Stop = []; events.notify = true;', invalid=True)
    for path in instructions:
        assert "Preview signed-in integrations." in scoped[path]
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
        assert role.get("agents") == (None if name == "worker" else {"enabled": False})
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
    recursive = render('trusted = true; nativeDelegation = true;')["files"]
    for name in ROLES:
        spec = tomllib.loads(recursive[f".codex/agents/{name}.toml"])
        assert "agents" not in spec and "sandbox_mode" not in spec
        assert "Delegate independent" in spec["developer_instructions"]
        assert "Do not delegate." not in spec["developer_instructions"]
        assert "disallowedTools:" not in recursive[f".claude/agents/{name}.md"]
        assert "readonly: true" not in recursive[f".cursor/agents/{name}.md"]
        assert "effect: deny" not in recursive[f".config/opencode/agents/{name}.md"]
    for bad in [
        'nativeDelegation = true;',
        'trusted = true; nativeDelegation = "yes";',
        'roleSettings.typo = {};',
        'roleSettings.coder.effort = "faster";',
        'roleSettings.coder.servers = [ "missing" ];',
        'roleSettings.worker.write = true;',
        'extraSkills.deslop = "collision";',
        'excludedSkills = [ "typo" ];',
        'skillRoots = [ ".claude" ".claude" ];',
        'skillRoots = [ "../outside" ];',
        'trusted = "yes";', 'tools = [ "git\nnew instruction" ];', "opencodeMajor = 3;"]:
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
    check_cli_auth()
    if args.clients:
        with tempfile.TemporaryDirectory(prefix="agent checks ") as directory:
            check_clients(Path(directory))
